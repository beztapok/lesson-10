# mlops-train-automation

Automated ML model training pipeline built with **AWS Step Functions**, **AWS Lambda**,
**Terraform** and **GitLab CI**.

A Step Function runs a two-step training pipeline — **ValidateData → LogMetrics** — where
each step is implemented as a Python Lambda function. The whole infrastructure is described
in Terraform, and GitLab CI starts the pipeline automatically on every `push`.

Owner: **beztapok**

---

## Project structure

```
mlops-train-automation/
├── terraform/
│   ├── main.tf            # IAM roles, 2 Lambdas, Step Function
│   ├── variables.tf       # configurable inputs (region, names, runtime)
│   └── lambda/
│       ├── validate.py        # ValidateData step
│       ├── log_metrics.py     # LogMetrics step
│       ├── validate.zip       # deployment archive
│       └── log_metrics.zip    # deployment archive
├── .gitlab-ci.yml         # train-model job (runs on push)
├── .gitignore
└── README.md
```

## Architecture

```
 push to GitLab
       │
       ▼
 GitLab CI  ──(aws stepfunctions start-execution)──►  Step Function
                                                       (training-pipeline)
                                                            │
                                            ┌───────────────┴───────────────┐
                                            ▼                               ▼
                                     ValidateData  ───────────────►   LogMetrics
                                     (validate Lambda)               (log_metrics Lambda)
```

Input JSON flows from CI into the Step Function, through `validate`, then into `log_metrics`.

---

## 1. How to build the Lambda `.zip` archives

The Lambda source lives in `terraform/lambda/`. Rebuild the archives whenever the Python
code changes:

```bash
cd terraform/lambda
zip validate.zip validate.py
zip log_metrics.zip log_metrics.py
```

Terraform attaches these archives to the `aws_lambda_function` resources via `filename`
and re-deploys automatically when `source_code_hash` changes.

## 2. How to deploy the infrastructure with Terraform

Requirements: Terraform ≥ 1.3 and AWS credentials available in the environment
(`AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_DEFAULT_REGION`).

```bash
cd terraform
terraform init
terraform validate     # optional: static check
terraform plan         # optional: preview changes
terraform apply        # type "yes" to create the resources
```

After `apply`, Terraform prints the outputs, including the Step Function ARN:

```bash
terraform output state_machine_arn
```

To remove everything again:

```bash
terraform destroy
```

### What Terraform creates

| Resource | Purpose |
|----------|---------|
| `aws_iam_role.lambda_role` | Execution role for both Lambdas (+ CloudWatch logs) |
| `aws_lambda_function.validate` | `ValidateData` step |
| `aws_lambda_function.log_metrics` | `LogMetrics` step |
| `aws_iam_role.sfn_role` | Role allowing the state machine to invoke the Lambdas |
| `aws_sfn_state_machine.training_pipeline` | Step Function `ValidateData → LogMetrics` |

## 3. How to run / verify the Step Function manually

### From the AWS Console
1. Open **Step Functions → State machines → `mlops-train-automation-training-pipeline`**.
2. Click **Start execution**.
3. Paste the example input (below) and click **Start execution**.
4. Watch the visual graph: `ValidateData` then `LogMetrics` should both turn green.
5. Inspect each step's input/output, and check **CloudWatch Logs** for the
   `Validating data...` and `Logging metrics...` messages.

### From the CLI

```bash
aws stepfunctions start-execution \
  --state-machine-arn "$(terraform -chdir=terraform output -raw state_machine_arn)" \
  --name "train-manual-$(date +%s)" \
  --input '{"source":"manual","commit":"local-test"}'
```

Check the result:

```bash
aws stepfunctions list-executions \
  --state-machine-arn "$(terraform -chdir=terraform output -raw state_machine_arn)"
```

## 4. How the GitLab CI job works

The `.gitlab-ci.yml` defines a single `train-model` job in the `train` stage that:

- uses the **official AWS CLI image** `amazon/aws-cli:2.15.0`;
- runs **only on `push`** events (`$CI_PIPELINE_SOURCE == "push"`);
- calls `aws stepfunctions start-execution` with a unique execution name and a JSON
  payload passed through `--input`.

### Required CI/CD variables

Set these under **GitLab → Settings → CI/CD → Variables** (or supply them through OIDC):

| Variable | Description |
|----------|-------------|
| `AWS_ACCESS_KEY_ID` | AWS access key (mark as *Masked*) |
| `AWS_SECRET_ACCESS_KEY` | AWS secret key (*Masked*, *Protected*) |
| `AWS_DEFAULT_REGION` | e.g. `eu-central-1` |
| `STATE_MACHINE_ARN` | ARN from `terraform output state_machine_arn` |

> Tip: prefer GitLab OIDC + an IAM role over long-lived keys when available.

### Example JSON passed by CI

```json
{
  "source": "gitlab-ci",
  "commit": "abc1234"
}
```

`commit` is filled at runtime from `$CI_COMMIT_SHORT_SHA`. The example for a manual run is
`{"source":"manual","commit":"local-test"}`.

---

## Local testing

```bash
# Python syntax + handler smoke test
python3 terraform/lambda/validate.py
python3 terraform/lambda/log_metrics.py

# Archive integrity
unzip -t terraform/lambda/validate.zip
unzip -t terraform/lambda/log_metrics.zip

# Terraform static checks
terraform -chdir=terraform fmt -check
terraform -chdir=terraform validate
```
