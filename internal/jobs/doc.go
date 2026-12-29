// Package jobs decides which issues become jobs and moves each job through its
// states: claimed, launched, finished or given up. It is filled in by the
// polling and job tickets in phase 1.
package jobs
