package main

import (
	"fmt"

	"golang.org/x/sys/windows"
)

func watchParentExit(pid int, onExit func()) error {
	if pid <= 0 || onExit == nil {
		return nil
	}

	handle, err := windows.OpenProcess(windows.SYNCHRONIZE, false, uint32(pid))
	if err != nil {
		return fmt.Errorf("open parent process %d: %w", pid, err)
	}

	go func() {
		defer windows.CloseHandle(handle)
		_, _ = windows.WaitForSingleObject(handle, windows.INFINITE)
		onExit()
	}()

	return nil
}
