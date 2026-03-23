package main

import (
	"database/sql"
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"time"

	_ "modernc.org/sqlite"
)

type JobStore struct {
	path string
	db   *sql.DB
}

func NewJobStore(path string) *JobStore {
	return &JobStore{path: path}
}

func (s *JobStore) Load() (map[string]*ScanJob, error) {
	if s == nil || s.path == "" {
		return map[string]*ScanJob{}, nil
	}
	if err := s.open(); err != nil {
		return nil, err
	}
	if err := s.init(); err != nil {
		return nil, err
	}

	rows, err := s.db.Query(`SELECT id, data FROM jobs`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	jobs := map[string]*ScanJob{}
	for rows.Next() {
		var id string
		var data string
		if err := rows.Scan(&id, &data); err != nil {
			return nil, err
		}
		var job ScanJob
		if err := json.Unmarshal([]byte(data), &job); err != nil {
			return nil, err
		}
		if job.ID == "" {
			job.ID = id
		}
		j := job
		jobs[j.ID] = &j
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}
	return jobs, nil
}

func (s *JobStore) Save(jobs map[string]*ScanJob) error {
	if s == nil || s.path == "" {
		return nil
	}
	if err := s.open(); err != nil {
		return err
	}
	if err := s.init(); err != nil {
		return err
	}

	tx, err := s.db.Begin()
	if err != nil {
		return err
	}
	defer func() {
		_ = tx.Rollback()
	}()

	if _, err := tx.Exec(`DELETE FROM jobs`); err != nil {
		return err
	}

	stmt, err := tx.Prepare(`
		INSERT INTO jobs (id, data, updated_utc)
		VALUES (?, ?, ?)
		ON CONFLICT(id) DO UPDATE SET data=excluded.data, updated_utc=excluded.updated_utc
	`)
	if err != nil {
		return err
	}
	defer stmt.Close()

	now := time.Now().UTC().Truncate(time.Second).Format(time.RFC3339)
	for id, job := range jobs {
		data, err := json.Marshal(job)
		if err != nil {
			return err
		}
		if _, err := stmt.Exec(id, string(data), now); err != nil {
			return err
		}
	}

	return tx.Commit()
}

func (s *JobStore) open() error {
	if s.db != nil {
		return nil
	}
	dir := filepath.Dir(s.path)
	if err := os.MkdirAll(dir, 0o755); err != nil {
		return err
	}
	db, err := sql.Open("sqlite", s.path)
	if err != nil {
		return err
	}
	if err := db.Ping(); err != nil {
		_ = db.Close()
		return err
	}
	s.db = db
	return nil
}

func (s *JobStore) init() error {
	if s.db == nil {
		return errors.New("db is not initialized")
	}
	_, err := s.db.Exec(`
		CREATE TABLE IF NOT EXISTS jobs (
			id TEXT PRIMARY KEY,
			data TEXT NOT NULL,
			updated_utc TEXT NOT NULL
		)
	`)
	return err
}
