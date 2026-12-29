package cli

import (
	"bytes"
	"strings"
	"testing"
)

func run(args ...string) (code int, stdout, stderr string) {
	var out, errOut bytes.Buffer
	code = Run(args, Env{Version: "1.2.3-dev.4", Stdout: &out, Stderr: &errOut})
	return code, out.String(), errOut.String()
}

func TestVersionPrintsTheBakedInVersion(t *testing.T) {
	for _, arg := range []string{"version", "--version", "-v"} {
		code, stdout, stderr := run(arg)
		if code != 0 || stdout != "heinzel 1.2.3-dev.4\n" || stderr != "" {
			t.Errorf("%s: got code %d, stdout %q, stderr %q", arg, code, stdout, stderr)
		}
	}
}

func TestHelpPrintsUsageToStdout(t *testing.T) {
	for _, arg := range []string{"help", "--help", "-h"} {
		code, stdout, _ := run(arg)
		if code != 0 || !strings.HasPrefix(stdout, "usage: heinzel") {
			t.Errorf("%s: got code %d, stdout %q", arg, code, stdout)
		}
	}
}

func TestNoCommandIsAUsageError(t *testing.T) {
	code, stdout, stderr := run()
	if code != 2 || stdout != "" || !strings.HasPrefix(stderr, "usage: heinzel") {
		t.Errorf("got code %d, stdout %q, stderr %q", code, stdout, stderr)
	}
}

func TestUnknownCommandIsAUsageError(t *testing.T) {
	code, _, stderr := run("serve-forever")
	if code != 2 || !strings.Contains(stderr, `unknown command "serve-forever"`) {
		t.Errorf("got code %d, stderr %q", code, stderr)
	}
}
