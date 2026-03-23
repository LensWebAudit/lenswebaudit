//go:build !windows

package main

func watchParentExit(pid int, onExit func()) error {
	return nil
}
