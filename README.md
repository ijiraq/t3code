# t3code

This image runs a headless T3 Code server as a CANFAR contributed service.

## Runtime behavior

- The container listens on port `5000`.
- `startup.sh` starts T3 Code on loopback port `3773`, then runs nginx on port `5000`.
- When CANFAR supplies `skaha_sessionid`, nginx serves T3 Code below
  `/session/contrib/<skaha_sessionid>/`.
- `startup.sh` mints a 24-hour T3 pairing token and writes the external
  CANFAR pairing URL to `$HOME/t3-pair-url.txt`. It also prints the URL to the
  container logs.
- The session ID is **not** a passcode. T3 uses the minted pairing token for
  authorization.

Set `CANFAR_WORKLOAD_URL` to override the default
`https://workloads.canfar.net` external origin. `SKAHA_SESSION_URL_PATH` can
override the derived `/session/contrib/<id>` path.

Build locally:

```sh
docker build -t t3code-canfar .
docker run --rm -p 5000:5000 \
  -e skaha_sessionid=test-session \
  t3code-canfar
```

## Harbor publishing variables

The GitHub Actions workflow requires these repository variables or secrets:

| Name | Kind | Example | Purpose |
|---|---|---|---|
| `CANFAR_REGISTRY_PROJECT` | repository variable | `t3code` | Harbor project name |
| `CANFAR_REGISTRY_USERNAME` | secret | `robot$github-actions` | Harbor robot-account username |
| `CANFAR_REGISTRY_PASSWORD` | secret | `...` | Harbor robot-account secret |

The workflow also uses the fixed registry hostname `images.canfar.net` and
publishes `<project>/t3code`. Do not put the registry password in repository
variables or source files.
