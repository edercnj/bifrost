# Repository Guidelines

This guide keeps contributions consistent across the static landing page, Terraform modules, and Terratest suite.

## Project Structure & Module Organization
- `src/bifrost-landing/`: Single-page marketing site (`index.html`, `styles.css`, `app.js`). No bundler; vanilla assets are served directly.
- `infra/terraform/modules/`: Reusable Terraform modules (`network`, `k8s_stamp`) plus provider locks. `infra/terraform/envs/dev/` wires modules into an example environment.
- `tests/infra/network/`: Go Terratest package exercising Terraform modules. `go.mod` pins Terratest and testify versions.
- `docs/`: Architecture notes, prompts, and story drafts; reference when changing flows or infra assumptions.
- `PULL_REQUEST_DRAFT.md`: House PR template; duplicate and adjust when opening a new PR.

## Build, Test, and Development Commands
- Landing preview: `cd src/bifrost-landing && python3 -m http.server 8000` then open `http://localhost:8000`.
- Terraform validation: `terraform -chdir=infra/terraform/modules/k8s_stamp validate` (or swap to `modules/network` or `envs/dev`).
- Safe Terratest: `cd tests/infra/network && go test -run TestK8sStampModuleValidate -count=1` (copies the module and runs `terraform validate` only).
- Full Terratest (creates cloud resources): `cd tests/infra/network && go test ./...` with AWS credentials configured; expect `terraform destroy` cleanup to be triggered automatically.

## Coding Style & Naming Conventions
- HTML/CSS/JS: Keep the current 2-space indentation, single quotes in JS, and no semicolons. Reuse CSS custom properties (`--bg-*`, `--accent-*`) and prefer small helper functions over new globals.
- Terraform: Run `terraform fmt -recursive`; keep variable/output names snake_case; tag resources consistently with `environment`, `bounded_context`, and `service_name` where applicable.
- Go tests: `gofmt` before committing; stick to `package test`, `t.Parallel()` where safe, and table-driven tests for new cases.

## Testing Guidelines
- Add unit-style validations alongside modules; prefer `terraform validate` or `plan` in CI-safe tests and keep live-provisioning tests clearly marked.
- Name files `*_test.go`; use `assert`/`require` from testify for clarity. Guard any test that requires AWS with docstrings and, if practical, a build tag or env guard.

## Commit & Pull Request Guidelines
- Follow conventional commits (`feat:`, `fix(scope):`, `refactor:`) as seen in history (`fix(infra): …`). Keep scopes small (`infra`, `landing`, `tests`).
- PRs should include: concise context, bullet list of main changes, explicit test commands and outcomes, linked issues/tickets, and screenshots or GIFs for landing tweaks. Include Terraform plan/validate output when infra changes.

## Security & Configuration Tips
- Never commit credentials, `.terraform` directories, or new state files; rely on env vars/`tfvars` kept outside the repo. Keep provider locks, but ignore local caches/binaries.
- For live Terratest runs, confirm the target AWS account, expected region, and cost safeguards; let the deferred `terraform destroy` finish before exiting the job.
