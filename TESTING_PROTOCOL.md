# Testing Protocol — mlops-train-automation

This document records the verification performed before declaring the task complete.
All checks are **local and non-destructive** (no AWS resources are created). Actual
`terraform apply` to a live AWS account is optional and described in the README.

Environment: Terraform v1.14.9, aws-cli 2.33.5, Python 3.12, zip/unzip.

| # | Check | Command (summary) | Result |
|---|-------|-------------------|--------|
| 1 | Lambda Python syntax compiles | `python3 -m py_compile validate.py log_metrics.py` | ✅ PASS |
| 2 | Lambda handlers run (smoke test) | `python3 validate.py` / `python3 log_metrics.py` | ✅ PASS — both return expected dicts |
| 3 | Zip archive integrity | `unzip -t validate.zip` / `log_metrics.zip` | ✅ PASS — no errors |
| 4 | Archives contain the handler files | `unzip -l *.zip \| grep *.py` | ✅ PASS |
| 5 | Terraform formatting | `terraform fmt -check -recursive` | ✅ PASS (after `fmt`) |
| 6 | Terraform init | `terraform init -backend=false` | ✅ PASS |
| 7 | Terraform validation | `terraform validate` | ✅ PASS — "The configuration is valid." |
| 8 | `.gitlab-ci.yml` valid YAML, correct job | YAML parse + assertions | ✅ PASS — `train-model`, image `amazon/aws-cli:2.15.0`, push rule, `start-execution` + `--input` |
| 9 | CI `--input` payload is valid JSON | `json.loads('{"source":...}')` | ✅ PASS |
| 10 | Step Function definition is valid JSON, 2 steps | render `jsonencode`, assert states | ✅ PASS — `ValidateData → LogMetrics`, `End=true` |
| 11 | Only the project owner referenced (no stray identities) | case-insensitive grep for unrelated names/emails | ✅ PASS — none found |
| 12 | Owner `beztapok` present | `grep -rl 'beztapok'` | ✅ PASS — README, both Lambdas, variables.tf |
| 13 | All required files exist | file existence loop | ✅ PASS — 8/8 present |

## Mapping to acceptance criteria

| Acceptance criterion | Evidence |
|----------------------|----------|
| Step Function via Terraform, ≥2 steps `ValidateData → LogMetrics` | `aws_sfn_state_machine.training_pipeline` in `main.tf`; Test 7, 10 |
| Lambdas in `terraform/lambda/` with `.zip` wired to `aws_lambda_function` | `filename`/`source_code_hash` in `main.tf`; Test 3, 4, 13 |
| `main.tf` has IAM roles (Lambda + Step Function), 2 Lambdas, Step Function | `lambda_role`, `sfn_role`, 2 `aws_lambda_function`, state machine; Test 7 |
| `.gitlab-ci.yml`: `train-model`, official AWS CLI image, `start-execution`, `--input`, on push | Test 8 |
| README: build zips, terraform apply, manual verify, CI job, example JSON | `README.md` sections 1–4 |

## How to reproduce

```bash
cd mlops-train-automation
python3 -m py_compile terraform/lambda/validate.py terraform/lambda/log_metrics.py
python3 terraform/lambda/validate.py
python3 terraform/lambda/log_metrics.py
unzip -t terraform/lambda/validate.zip
unzip -t terraform/lambda/log_metrics.zip
terraform -chdir=terraform init -backend=false
terraform -chdir=terraform validate
python3 -c "import yaml; yaml.safe_load(open('.gitlab-ci.yml'))"
```

**Conclusion:** all 13 checks pass and every acceptance criterion is satisfied.
