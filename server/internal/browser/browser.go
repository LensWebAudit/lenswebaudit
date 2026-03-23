package browser

import (
	"context"
	"errors"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strings"
)

type Renderer struct {
	command string
}

func NewRenderer() *Renderer {
	return &Renderer{command: detectBrowserBinary()}
}

func (r *Renderer) Available() bool {
	return r != nil && strings.TrimSpace(r.command) != ""
}

func (r *Renderer) DumpDOM(ctx context.Context, rawURL string) (string, error) {
	if !r.Available() {
		return "", errors.New("browser not available")
	}
	if strings.TrimSpace(rawURL) == "" {
		return "", errors.New("url required")
	}

	profileDir, err := os.MkdirTemp("", "lenswebaudit-browser-*")
	if err != nil {
		return "", err
	}
	defer os.RemoveAll(profileDir)

	args := []string{
		"--headless",
		"--disable-gpu",
		"--disable-dev-shm-usage",
		"--no-first-run",
		"--no-default-browser-check",
		"--hide-scrollbars",
		"--disable-background-networking",
		"--disable-background-timer-throttling",
		"--disable-renderer-backgrounding",
		"--virtual-time-budget=3000",
		"--user-data-dir=" + profileDir,
		"--dump-dom",
		rawURL,
	}

	cmd := exec.CommandContext(ctx, r.command, args...)
	output, err := cmd.Output()
	if err != nil {
		if exitErr, ok := err.(*exec.ExitError); ok && len(exitErr.Stderr) > 0 {
			return "", errors.New(strings.TrimSpace(string(exitErr.Stderr)))
		}
		return "", err
	}
	return string(output), nil
}

func detectBrowserBinary() string {
	for _, candidate := range browserCandidates() {
		if candidate == "" {
			continue
		}
		if strings.Contains(candidate, string(filepath.Separator)) {
			if _, err := os.Stat(candidate); err == nil {
				return candidate
			}
			continue
		}
		if resolved, err := exec.LookPath(candidate); err == nil {
			return resolved
		}
	}
	return ""
}

func browserCandidates() []string {
	switch runtime.GOOS {
	case "windows":
		programFiles := os.Getenv("ProgramFiles")
		programFilesX86 := os.Getenv("ProgramFiles(x86)")
		localAppData := os.Getenv("LOCALAPPDATA")
		return []string{
			"msedge.exe",
			"chrome.exe",
			"chromium.exe",
			filepath.Join(programFiles, "Microsoft", "Edge", "Application", "msedge.exe"),
			filepath.Join(programFilesX86, "Microsoft", "Edge", "Application", "msedge.exe"),
			filepath.Join(localAppData, "Google", "Chrome", "Application", "chrome.exe"),
			filepath.Join(programFiles, "Google", "Chrome", "Application", "chrome.exe"),
			filepath.Join(programFilesX86, "Google", "Chrome", "Application", "chrome.exe"),
		}
	case "darwin":
		return []string{
			"/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge",
			"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
			"/Applications/Chromium.app/Contents/MacOS/Chromium",
			"google-chrome",
			"chromium",
		}
	default:
		return []string{
			"microsoft-edge",
			"google-chrome",
			"chromium-browser",
			"chromium",
		}
	}
}
