# CI/CD Pipeline to AWS EC2 with Automatic Rollback

A small Flask application deployed to AWS EC2 through a four-stage Azure Pipelines workflow. Every release is tested, versioned, approved and health-checked. If a new release is unhealthy, the server returns to the previous version automatically.

**Stack:** Azure Pipelines, AWS EC2, IAM, Security Groups, Bash, Python (Flask, gunicorn, pytest), systemd, GitHub

## How it works

```mermaid
flowchart LR
    PR[Pull request] --> B[Build]
    B --> T[Test]
    T --> P[Package]
    P -->|main only| A{Manual approval}
    A --> D[Deploy to EC2]
    D --> H{Healthy?}
    H -->|Yes| L[Release is live]
    H -->|No| R[Restore previous release]
```

| Stage | What it does |
|---|---|
| **Build** | Installs dependencies and compiles the application |
| **Test** | Runs pytest and publishes the results |
| **Package** | Creates `app-<build ID>.tar.gz` as a pipeline artifact |
| **Deploy** | After approval, copies the package to EC2 over SSH, activates it and checks its health |

Pull requests run Build, Test and Package. Deploy runs only on `main`.

## Deployment and rollback

Each release has its own folder, and a symbolic link points to the live one:

```text
/opt/app/
├── current -> releases/app-10
└── releases/
    ├── app-8/
    └── app-10/
```

[`deploy.sh`](deploy.sh) does the following:

1. Extracts the package into a new release folder and installs its dependencies.
2. Points `current` to the new release and restarts the systemd service.
3. Calls `/health` up to 15 times, waiting 2 seconds after each failed attempt.
4. If the release stays unhealthy, points `current` back to the previous release and restarts.
5. Fails the pipeline run after a rollback, so the bad release is visible.

If dependency installation fails, the script stops before step 2 and the live version is not touched.

### Rollback test

I removed `gunicorn` from `requirements.txt` to simulate a bad release. The tests passed because they only need Flask, but the service could not start on EC2.

```text
app-12 is unhealthy. Rolling back to /opt/app/releases/app-10
{"status":"ok"}
Rollback succeeded in 2s
```

The 2 seconds covers the restore only. Detecting the failure takes about 30 seconds more.

## Security

- **SSH access:** the pipeline opens port 22 only for the build agent's IP address and removes the rule when the script exits.
- **IAM:** the pipeline user can describe instances and change inbound rules on one security group.
- **Secrets:** the AWS keys are stored in an Azure DevOps variable group and the SSH key in secure files. None are in this repository.
- **Host verification:** the server's SSH host key is pinned, with strict checking enabled.
- **Branch protection:** changes to `main` need a pull request and a passing pipeline.

## Problems solved

| Problem | Cause | Fix |
|---|---|---|
| A failing test reached `main` | The pipeline did not run on pull requests | Enabled the PR trigger and made the pipeline a required check |
| Deployment failed with `NoCredentials` | Azure Pipelines does not pass secret variables to scripts automatically | Mapped the secrets explicitly through `env` |

## Run locally

Requires Python 3.12.

```bash
python -m venv .venv
source .venv/bin/activate   # Windows: .venv\Scripts\activate
pip install -r requirements.txt
python -m pytest
flask --app app run --port 8000
```

- `GET /` returns the application name and version
- `GET /health` returns `{"status":"ok"}`

## Limitations and next steps

- Restarting one instance causes a short interruption. A blue-green deployment behind a load balancer would avoid it.
- The tests do not start the application with gunicorn. A pre-deployment smoke test would have caught the simulated failure.
- The AWS access keys are long-lived. OpenID Connect would replace them with short-lived credentials.
- The server was set up by hand. Terraform would make it repeatable.
