package test

import (
	"io"
	"io/fs"
	"os"
	"path/filepath"
	"testing"

	"github.com/gruntwork-io/terratest/modules/terraform"
)

func TestK8sStampModuleValidate(t *testing.T) {
	t.Parallel()

	tempDir := t.TempDir()
	moduleSrc := filepath.Clean("../../../infra/terraform/modules/k8s_stamp")
	copyModule(t, moduleSrc, tempDir)

	terraformOptions := &terraform.Options{
		TerraformDir: tempDir,
		NoColor:      true,
	}

	terraform.Init(t, terraformOptions)
	terraform.Validate(t, terraformOptions)
}

func copyModule(t *testing.T, src, dst string) {
	t.Helper()

	err := filepath.WalkDir(src, func(path string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}

		rel, err := filepath.Rel(src, path)
		if err != nil {
			return err
		}

		if rel == "." {
			return nil
		}

		if d.IsDir() {
			if d.Name() == ".terraform" {
				return filepath.SkipDir
			}

			return os.MkdirAll(filepath.Join(dst, rel), 0o755)
		}

		return copyFile(filepath.Join(dst, rel), path)
	})

	if err != nil {
		t.Fatalf("failed to copy module: %v", err)
	}
}

func copyFile(dst, src string) error {
	if err := os.MkdirAll(filepath.Dir(dst), 0o755); err != nil {
		return err
	}

	in, err := os.Open(src)
	if err != nil {
		return err
	}
	defer in.Close()

	out, err := os.Create(dst)
	if err != nil {
		return err
	}
	defer out.Close()

	if _, err := io.Copy(out, in); err != nil {
		return err
	}

	return out.Close()
}
