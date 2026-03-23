package main

import (
	"context"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"log"
	"net/http"
	"os"
	"os/signal"
	"path"
	"sort"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"
	"syscall"
	"time"

	"golang.org/x/net/websocket"

	"lenswebaudit/internal/agent"
	"lenswebaudit/internal/aiagent"
	"lenswebaudit/internal/models"
	"lenswebaudit/internal/report"
)

type ScanRequest struct {
	URL       string            `json:"url"`
	Config    models.ScanConfig `json:"config"`
	IncludeAI bool              `json:"include_ai"`
	AIConfig  aiagent.Config    `json:"ai_config"`
}

type ScanJob struct {
	ID         string             `json:"id"`
	URL        string             `json:"url,omitempty"`
	Status     string             `json:"status"`
	Error      string             `json:"error,omitempty"`
	StartedUTC string             `json:"started_utc,omitempty"`
	EndedUTC   string             `json:"ended_utc,omitempty"`
	Result     *models.ScanResult `json:"result,omitempty"`
	AI         *aiagent.AIReport  `json:"ai,omitempty"`
}

type Event struct {
	Type   string      `json:"type"`
	JobID  string      `json:"job_id,omitempty"`
	Step   string      `json:"step,omitempty"`
	Status string      `json:"status,omitempty"`
	Detail string      `json:"detail,omitempty"`
	Data   interface{} `json:"data,omitempty"`
}

type ScanJobSummary struct {
	ID         string `json:"id"`
	URL        string `json:"url,omitempty"`
	Status     string `json:"status"`
	Error      string `json:"error,omitempty"`
	StartedUTC string `json:"started_utc,omitempty"`
	EndedUTC   string `json:"ended_utc,omitempty"`
}

type Server struct {
	mu      sync.Mutex
	jobs    map[string]*ScanJob
	clients map[*websocket.Conn]struct{}
	subs    map[*websocket.Conn]map[string]struct{}
	counter atomic.Int64
	store   *JobStore
	sem     chan struct{}
	cancels map[string]context.CancelFunc
}

func main() {
	addr := flag.String("addr", "127.0.0.1", "Адрес для привязки")
	port := flag.Int("port", 7071, "Порт сервера")
	storePath := flag.String("data", "data/scan_jobs.db", "Путь к файлу хранения результатов (SQLite)")
	maxParallel := flag.Int("max-parallel", 2, "Максимум параллельных сканов")
	parentPID := flag.Int("parent-pid", 0, "PID родительского UI-процесса для автоостановки")
	flag.Parse()

	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	ctx, cancel := context.WithCancel(ctx)
	defer cancel()

	if *parentPID > 0 {
		if err := watchParentExit(*parentPID, func() {
			log.Printf("parent process %d exited; shutting down", *parentPID)
			cancel()
		}); err != nil {
			log.Printf("parent watchdog disabled: %v", err)
		}
	}

	store := NewJobStore(*storePath)
	jobs, err := store.Load()
	if err != nil {
		log.Printf("storage load error: %v", err)
		jobs = map[string]*ScanJob{}
	}

	srv := &Server{
		jobs:    jobs,
		clients: map[*websocket.Conn]struct{}{},
		subs:    map[*websocket.Conn]map[string]struct{}{},
		store:   store,
		sem:     make(chan struct{}, max(1, *maxParallel)),
		cancels: map[string]context.CancelFunc{},
	}

	mux := http.NewServeMux()
	mux.HandleFunc("/health", srv.handleHealth)
	mux.HandleFunc("/config/default", srv.handleDefaultConfig)
	mux.HandleFunc("/scan", srv.handleScan)
	mux.HandleFunc("/scan/", srv.handleScanByID)
	mux.HandleFunc("/scan/latest", srv.handleScanLatest)
	mux.HandleFunc("/scans", srv.handleScans)
	mux.Handle("/ws", websocket.Server{
		Handler:   websocket.Handler(srv.handleWS),
		Handshake: func(*websocket.Config, *http.Request) error { return nil },
	})

	listen := fmt.Sprintf("%s:%d", *addr, *port)
	log.Printf("LensWebAudit server listening on %s", listen)
	httpSrv := &http.Server{
		Addr:              listen,
		Handler:           mux,
		ReadHeaderTimeout: 5 * time.Second,
		ReadTimeout:       30 * time.Second,
		WriteTimeout:      30 * time.Second,
		IdleTimeout:       60 * time.Second,
	}
	go func() {
		<-ctx.Done()
		shutdownCtx, shutdownCancel := context.WithTimeout(context.Background(), 3*time.Second)
		defer shutdownCancel()
		if err := httpSrv.Shutdown(shutdownCtx); err != nil && !errors.Is(err, http.ErrServerClosed) {
			log.Printf("http shutdown error: %v", err)
		}
	}()

	if err := httpSrv.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
		log.Fatal(err)
	}
}

func (s *Server) handleHealth(w http.ResponseWriter, r *http.Request) {
	writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
}

func (s *Server) handleDefaultConfig(w http.ResponseWriter, r *http.Request) {
	writeJSON(w, http.StatusOK, defaultConfig())
}

func (s *Server) handleScan(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeJSON(w, http.StatusMethodNotAllowed, map[string]string{"error": "method not allowed"})
		return
	}
	defer r.Body.Close()
	var req ScanRequest
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]string{"error": "bad json"})
		return
	}
	if strings.TrimSpace(req.URL) == "" {
		writeJSON(w, http.StatusBadRequest, map[string]string{"error": "url required"})
		return
	}
	req.URL = strings.TrimSpace(req.URL)
	cfg, err := normalizeConfig(req.Config)
	if err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]string{"error": err.Error()})
		return
	}
	req.Config = cfg

	ctx, cancel := context.WithCancel(context.Background())
	s.mu.Lock()
	job := &ScanJob{
		ID:         s.nextID(),
		URL:        req.URL,
		Status:     "queued",
		StartedUTC: time.Now().UTC().Truncate(time.Second).Format(time.RFC3339),
	}
	s.jobs[job.ID] = job
	s.cancels[job.ID] = cancel
	s.saveJobsLocked()
	s.mu.Unlock()
	s.broadcast(Event{Type: "job", JobID: job.ID, Data: *job})

	s.broadcast(Event{Type: "scan", JobID: job.ID, Status: "queued"})
	go s.runScan(ctx, job.ID, req)

	writeJSON(w, http.StatusAccepted, map[string]string{"id": job.ID})
}

func (s *Server) handleScanByID(w http.ResponseWriter, r *http.Request) {
	if strings.HasSuffix(r.URL.Path, "/report") {
		s.handleScanReport(w, r)
		return
	}
	if strings.HasSuffix(r.URL.Path, "/cancel") || strings.HasSuffix(r.URL.Path, "/stop") {
		s.handleScanCancel(w, r)
		return
	}
	id := path.Base(r.URL.Path)
	if r.Method == http.MethodDelete {
		s.deleteJob(w, id)
		return
	}
	if r.Method != http.MethodGet {
		writeJSON(w, http.StatusMethodNotAllowed, map[string]string{"error": "method not allowed"})
		return
	}
	s.mu.Lock()
	job, ok := s.jobs[id]
	s.mu.Unlock()
	if !ok {
		writeJSON(w, http.StatusNotFound, map[string]string{"error": "not found"})
		return
	}
	writeJSON(w, http.StatusOK, job)
}

func (s *Server) handleScanCancel(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeJSON(w, http.StatusMethodNotAllowed, map[string]string{"error": "method not allowed"})
		return
	}
	id := path.Base(path.Dir(r.URL.Path))
	if strings.TrimSpace(id) == "" {
		writeJSON(w, http.StatusBadRequest, map[string]string{"error": "id required"})
		return
	}
	s.mu.Lock()
	job, ok := s.jobs[id]
	if !ok {
		s.mu.Unlock()
		writeJSON(w, http.StatusNotFound, map[string]string{"error": "not found"})
		return
	}
	if job.Status == "completed" || job.Status == "failed" || job.Status == "error" || job.Status == "canceled" {
		s.mu.Unlock()
		writeJSON(w, http.StatusConflict, map[string]string{"error": "scan already finished"})
		return
	}
	cancel := s.cancels[id]
	s.mu.Unlock()
	if cancel != nil {
		cancel()
	}
	s.markCanceled(id, "canceled by user")
	writeJSON(w, http.StatusOK, map[string]string{"status": "canceled"})
}

func (s *Server) handleScans(w http.ResponseWriter, r *http.Request) {
	if r.Method == http.MethodDelete {
		s.deleteScans(w, r)
		return
	}
	if r.Method != http.MethodGet {
		writeJSON(w, http.StatusMethodNotAllowed, map[string]string{"error": "method not allowed"})
		return
	}
	statusFilter := strings.TrimSpace(r.URL.Query().Get("status"))
	full := strings.EqualFold(r.URL.Query().Get("full"), "true") || r.URL.Query().Get("full") == "1"
	limit := parseIntQuery(r, "limit", 50)
	if limit <= 0 {
		limit = 50
	}
	if limit > 500 {
		limit = 500
	}

	s.mu.Lock()
	list := make([]*ScanJob, 0, len(s.jobs))
	for _, j := range s.jobs {
		if statusFilter != "" && j.Status != statusFilter {
			continue
		}
		list = append(list, j)
	}
	s.mu.Unlock()

	sort.Slice(list, func(i, j int) bool {
		return list[i].StartedUTC > list[j].StartedUTC
	})
	if len(list) > limit {
		list = list[:limit]
	}

	if full {
		writeJSON(w, http.StatusOK, list)
		return
	}
	out := make([]ScanJobSummary, 0, len(list))
	for _, j := range list {
		out = append(out, ScanJobSummary{
			ID:         j.ID,
			URL:        j.URL,
			Status:     j.Status,
			Error:      j.Error,
			StartedUTC: j.StartedUTC,
			EndedUTC:   j.EndedUTC,
		})
	}
	writeJSON(w, http.StatusOK, out)
}

func (s *Server) handleScanLatest(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodGet {
		writeJSON(w, http.StatusMethodNotAllowed, map[string]string{"error": "method not allowed"})
		return
	}
	s.mu.Lock()
	var latest *ScanJob
	for _, j := range s.jobs {
		if latest == nil || j.StartedUTC > latest.StartedUTC {
			latest = j
		}
	}
	s.mu.Unlock()
	if latest == nil {
		writeJSON(w, http.StatusNotFound, map[string]string{"error": "not found"})
		return
	}
	writeJSON(w, http.StatusOK, latest)
}

func (s *Server) handleScanReport(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodGet {
		writeJSON(w, http.StatusMethodNotAllowed, map[string]string{"error": "method not allowed"})
		return
	}
	trimmed := strings.TrimSuffix(r.URL.Path, "/report")
	id := path.Base(trimmed)

	s.mu.Lock()
	job, ok := s.jobs[id]
	s.mu.Unlock()
	if !ok || job == nil || job.Result == nil {
		writeJSON(w, http.StatusNotFound, map[string]string{"error": "not found"})
		return
	}

	format := strings.ToLower(strings.TrimSpace(r.URL.Query().Get("format")))
	if format == "" {
		format = "text"
	}
	if strings.HasPrefix(format, "ai") {
		aiReport := job.AI
		if aiReport == nil && job.Result != nil {
			cfg := aiagent.Config{MaxTopItems: 3}
			report := aiagent.Generate(*job.Result, cfg)
			aiReport = &report
			s.updateJob(id, func(job *ScanJob) {
				job.AI = aiReport
			})
		}
		if aiReport == nil {
			writeJSON(w, http.StatusNotFound, map[string]string{"error": "ai report not available"})
			return
		}
		switch format {
		case "ai_html":
			w.Header().Set("Content-Type", "text/html; charset=utf-8")
			_, _ = w.Write([]byte(aiagent.RenderHTML(*aiReport)))
		case "ai_json":
			w.Header().Set("Content-Type", "application/json; charset=utf-8")
			_, _ = w.Write([]byte(aiagent.RenderJSON(*aiReport)))
		default:
			w.Header().Set("Content-Type", "text/plain; charset=utf-8")
			_, _ = w.Write([]byte(aiagent.RenderText(*aiReport)))
		}
		return
	}
	switch format {
	case "html":
		w.Header().Set("Content-Type", "text/html; charset=utf-8")
		_, _ = w.Write([]byte(report.RenderHTML(*job.Result)))
	case "json":
		w.Header().Set("Content-Type", "application/json; charset=utf-8")
		_, _ = w.Write([]byte(report.RenderJSON(*job.Result)))
	default:
		w.Header().Set("Content-Type", "text/plain; charset=utf-8")
		_, _ = w.Write([]byte(report.RenderText(*job.Result)))
	}
}

func (s *Server) runScan(ctx context.Context, id string, req ScanRequest) {
	defer s.clearCancel(id)
	defer func() {
		if r := recover(); r != nil {
			msg := fmt.Sprintf("panic: %v", r)
			log.Printf("scan %s failed: %s", id, msg)
			s.updateJob(id, func(job *ScanJob) {
				job.Status = "failed"
				job.Error = msg
				job.EndedUTC = time.Now().UTC().Truncate(time.Second).Format(time.RFC3339)
			})
			s.broadcast(Event{Type: "scan", JobID: id, Status: "failed", Detail: msg})
		}
	}()
	if ctx.Err() != nil {
		s.markCanceled(id, "canceled")
		return
	}
	s.acquireSlot()
	defer s.releaseSlot()
	if ctx.Err() != nil {
		s.markCanceled(id, "canceled")
		return
	}
	s.updateJob(id, func(job *ScanJob) {
		job.Status = "running"
	})
	s.broadcast(Event{Type: "scan", JobID: id, Status: "running"})

	progress := func(ev agent.ProgressEvent) {
		if ctx.Err() != nil {
			return
		}
		s.broadcast(Event{
			Type:   "step",
			JobID:  id,
			Step:   ev.Step,
			Status: ev.Status,
			Detail: ev.Detail,
		})
	}

	result := agent.Run(ctx, req.URL, req.Config, progress)
	if ctx.Err() != nil {
		s.markCanceled(id, "canceled")
		return
	}
	var ai *aiagent.AIReport
	if req.IncludeAI {
		cfg := req.AIConfig
		if cfg.MaxTopItems <= 0 {
			cfg.MaxTopItems = 3
		}
		report := aiagent.Generate(result, cfg)
		ai = &report
	}
	if ctx.Err() != nil {
		s.markCanceled(id, "canceled")
		return
	}

	s.updateJob(id, func(job *ScanJob) {
		job.Status = "completed"
		job.Result = &result
		job.AI = ai
		job.EndedUTC = time.Now().UTC().Truncate(time.Second).Format(time.RFC3339)
	})
	s.broadcast(Event{Type: "scan", JobID: id, Status: "completed"})
}

func (s *Server) handleWS(ws *websocket.Conn) {
	s.mu.Lock()
	s.clients[ws] = struct{}{}
	s.subs[ws] = map[string]struct{}{"*": {}}
	s.mu.Unlock()
	s.sendEvent(ws, Event{
		Type: "hello",
		Data: map[string]any{
			"server_time": time.Now().UTC().Truncate(time.Second).Format(time.RFC3339),
		},
	})
	s.sendSnapshot(ws)

	defer func() {
		s.mu.Lock()
		delete(s.clients, ws)
		delete(s.subs, ws)
		s.mu.Unlock()
		_ = ws.Close()
	}()

	for {
		var msg string
		if err := websocket.Message.Receive(ws, &msg); err != nil {
			return
		}
		s.handleWSMessage(ws, msg)
	}
}

func (s *Server) broadcast(ev Event) {
	s.mu.Lock()
	clients := make([]*websocket.Conn, 0, len(s.clients))
	for c := range s.clients {
		if s.isSubscribedLocked(c, ev) {
			clients = append(clients, c)
		}
	}
	s.mu.Unlock()

	payload, _ := json.Marshal(ev)
	for _, c := range clients {
		_ = websocket.Message.Send(c, string(payload))
	}
}

func (s *Server) updateJob(id string, fn func(*ScanJob)) {
	s.mu.Lock()
	job, ok := s.jobs[id]
	if !ok {
		s.mu.Unlock()
		return
	}
	fn(job)
	s.saveJobsLocked()
	jobCopy := *job
	s.mu.Unlock()
	s.broadcast(Event{Type: "job", JobID: id, Data: jobCopy})
}

func (s *Server) clearCancel(id string) {
	s.mu.Lock()
	if cancel, ok := s.cancels[id]; ok && cancel != nil {
		cancel()
	}
	delete(s.cancels, id)
	s.mu.Unlock()
}

func (s *Server) markCanceled(id string, reason string) {
	now := time.Now().UTC().Truncate(time.Second).Format(time.RFC3339)
	s.updateJob(id, func(job *ScanJob) {
		if job.Status == "completed" || job.Status == "failed" || job.Status == "error" {
			return
		}
		job.Status = "canceled"
		if strings.TrimSpace(reason) == "" {
			job.Error = "canceled"
		} else {
			job.Error = reason
		}
		job.EndedUTC = now
	})
	s.broadcast(Event{Type: "scan", JobID: id, Status: "canceled"})
}

func (s *Server) saveJobsLocked() {
	if s.store == nil {
		return
	}
	if err := s.store.Save(s.jobs); err != nil {
		log.Printf("storage save error: %v", err)
	}
}

func (s *Server) sendSnapshot(ws *websocket.Conn) {
	s.mu.Lock()
	out := make([]ScanJobSummary, 0, len(s.jobs))
	for _, j := range s.jobs {
		out = append(out, ScanJobSummary{
			ID:         j.ID,
			URL:        j.URL,
			Status:     j.Status,
			Error:      j.Error,
			StartedUTC: j.StartedUTC,
			EndedUTC:   j.EndedUTC,
		})
	}
	s.mu.Unlock()

	s.sendEvent(ws, Event{
		Type: "snapshot",
		Data: map[string]any{"jobs": out},
	})
}

func (s *Server) handleWSMessage(ws *websocket.Conn, msg string) {
	var cmd map[string]any
	if err := json.Unmarshal([]byte(msg), &cmd); err != nil {
		return
	}
	typ, _ := cmd["type"].(string)
	switch typ {
	case "ping":
		s.sendEvent(ws, Event{Type: "pong", Data: map[string]any{
			"server_time": time.Now().UTC().Truncate(time.Second).Format(time.RFC3339),
		}})
	case "list":
		s.sendSnapshot(ws)
	case "get":
		id, _ := cmd["job_id"].(string)
		if strings.TrimSpace(id) == "" {
			return
		}
		s.mu.Lock()
		job := s.jobs[id]
		s.mu.Unlock()
		if job == nil {
			s.sendEvent(ws, Event{Type: "job", JobID: id, Status: "not_found"})
			return
		}
		s.sendEvent(ws, Event{Type: "job", JobID: id, Data: *job})
	case "subscribe":
		id, _ := cmd["job_id"].(string)
		s.setSubscription(ws, id, true)
	case "unsubscribe":
		id, _ := cmd["job_id"].(string)
		s.setSubscription(ws, id, false)
	}
}

func (s *Server) sendEvent(ws *websocket.Conn, ev Event) {
	payload, _ := json.Marshal(ev)
	_ = websocket.Message.Send(ws, string(payload))
}

func (s *Server) isSubscribedLocked(ws *websocket.Conn, ev Event) bool {
	sub := s.subs[ws]
	if sub == nil {
		return true
	}
	if _, ok := sub["*"]; ok {
		return true
	}
	if strings.TrimSpace(ev.JobID) == "" {
		return true
	}
	_, ok := sub[ev.JobID]
	return ok
}

func (s *Server) setSubscription(ws *websocket.Conn, jobID string, enable bool) {
	s.mu.Lock()
	defer s.mu.Unlock()
	sub := s.subs[ws]
	if sub == nil {
		sub = map[string]struct{}{}
		s.subs[ws] = sub
	}
	jobID = strings.TrimSpace(jobID)
	if jobID == "" {
		return
	}
	if jobID == "*" || strings.EqualFold(jobID, "all") {
		if enable {
			s.subs[ws] = map[string]struct{}{"*": {}}
		} else {
			delete(sub, "*")
		}
		return
	}
	if enable {
		delete(sub, "*")
		sub[jobID] = struct{}{}
		return
	}
	delete(sub, jobID)
}

func (s *Server) nextID() string {
	n := s.counter.Add(1)
	return strconv.FormatInt(time.Now().Unix(), 10) + "-" + strconv.FormatInt(n, 10)
}

func writeJSON(w http.ResponseWriter, code int, v interface{}) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.WriteHeader(code)
	_ = json.NewEncoder(w).Encode(v)
}

func parseIntQuery(r *http.Request, key string, fallback int) int {
	val := strings.TrimSpace(r.URL.Query().Get(key))
	if val == "" {
		return fallback
	}
	n, err := strconv.Atoi(val)
	if err != nil {
		return fallback
	}
	return n
}

func (s *Server) deleteJob(w http.ResponseWriter, id string) {
	s.mu.Lock()
	_, ok := s.jobs[id]
	if !ok {
		s.mu.Unlock()
		writeJSON(w, http.StatusNotFound, map[string]string{"error": "not found"})
		return
	}
	delete(s.jobs, id)
	delete(s.cancels, id)
	s.saveJobsLocked()
	s.mu.Unlock()
	w.WriteHeader(http.StatusNoContent)
	s.broadcast(Event{Type: "job", JobID: id, Status: "deleted"})
}

func (s *Server) deleteScans(w http.ResponseWriter, r *http.Request) {
	statusFilter := strings.TrimSpace(r.URL.Query().Get("status"))
	deleted := 0
	s.mu.Lock()
	for id, job := range s.jobs {
		if statusFilter != "" && job.Status != statusFilter {
			continue
		}
		delete(s.jobs, id)
		delete(s.cancels, id)
		deleted++
	}
	s.saveJobsLocked()
	s.mu.Unlock()
	writeJSON(w, http.StatusOK, map[string]any{"deleted": deleted})
}

func (s *Server) acquireSlot() {
	if s.sem == nil {
		return
	}
	s.sem <- struct{}{}
}

func (s *Server) releaseSlot() {
	if s.sem == nil {
		return
	}
	<-s.sem
}

func max(a, b int) int {
	if a > b {
		return a
	}
	return b
}

func normalizeConfig(cfg models.ScanConfig) (models.ScanConfig, error) {
	if isZeroConfig(cfg) {
		return defaultConfig(), nil
	}
	if strings.TrimSpace(cfg.UserAgent) == "" {
		cfg.UserAgent = defaultConfig().UserAgent
	}
	if cfg.MaxDepth <= 0 {
		return cfg, fmt.Errorf("max_depth must be >= 1")
	}
	if cfg.MaxPages <= 0 {
		return cfg, fmt.Errorf("max_pages must be >= 1")
	}
	if cfg.TimeoutSec <= 0 {
		return cfg, fmt.Errorf("timeout_sec must be >= 1")
	}
	if cfg.MaxResponseBytes <= 0 {
		return cfg, fmt.Errorf("max_response_bytes must be >= 1")
	}
	if cfg.MaxDirsToCheck < 0 {
		return cfg, fmt.Errorf("max_dirs_to_check must be >= 0")
	}
	if cfg.MaxFilesToCheck < 0 {
		return cfg, fmt.Errorf("max_files_to_check must be >= 0")
	}
	if cfg.Active.MaxRequests < 0 {
		return cfg, fmt.Errorf("active.max_requests must be >= 0")
	}
	if cfg.Active.RateLimitMs < 0 {
		return cfg, fmt.Errorf("active.rate_limit_ms must be >= 0")
	}
	if cfg.Active.MaxFormTests < 0 {
		return cfg, fmt.Errorf("active.max_form_tests must be >= 0")
	}
	if cfg.Active.MaxParamTests < 0 {
		return cfg, fmt.Errorf("active.max_param_tests must be >= 0")
	}
	return cfg, nil
}

func isZeroConfig(cfg models.ScanConfig) bool {
	return cfg.MaxDepth == 0 &&
		cfg.MaxPages == 0 &&
		cfg.TimeoutSec == 0 &&
		cfg.MaxResponseBytes == 0 &&
		strings.TrimSpace(cfg.UserAgent) == "" &&
		len(cfg.ExcludePrefixes) == 0 &&
		!cfg.RespectRobots &&
		!cfg.VerifyTLS &&
		cfg.MaxDirsToCheck == 0 &&
		cfg.MaxFilesToCheck == 0 &&
		!cfg.Active.Enabled &&
		cfg.Active.MaxRequests == 0 &&
		cfg.Active.RateLimitMs == 0 &&
		cfg.Active.MaxFormTests == 0 &&
		cfg.Active.MaxParamTests == 0 &&
		!cfg.Active.EnableMethodTests &&
		!cfg.Active.EnableXSS &&
		!cfg.Active.EnableSQLi &&
		len(cfg.Active.Paths) == 0 &&
		len(cfg.Active.SQLPayloads) == 0
}

func defaultConfig() models.ScanConfig {
	return models.ScanConfig{
		MaxDepth:         2,
		MaxPages:         40,
		TimeoutSec:       10,
		MaxResponseBytes: 1_000_000,
		UserAgent:        "LensWebAudit/0.1 (agent)",
		ExcludePrefixes:  nil,
		RespectRobots:    true,
		VerifyTLS:        true,
		MaxDirsToCheck:   12,
		MaxFilesToCheck:  18,
		Active: models.ActiveConfig{
			Enabled:           true,
			MaxRequests:       120,
			RateLimitMs:       250,
			MaxFormTests:      6,
			MaxParamTests:     20,
			EnableMethodTests: true,
			EnableXSS:         true,
			EnableSQLi:        true,
			Paths: []string{
				"/admin",
				"/login",
				"/backup",
				"/uploads",
			},
			SQLPayloads: []string{
				"'",
				"1' OR '1'='1",
				"1' OR SLEEP({{delay}})-- ",
				"1';SELECT pg_sleep({{delay}})--",
				"1';WAITFOR DELAY '0:0:{{delay}}'--",
			},
		},
	}
}
