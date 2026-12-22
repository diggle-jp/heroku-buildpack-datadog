# Datadog Agent Cloud Native Buildpack

This repository is a Cloud Native Buildpack for Fir-generation Heroku apps.
It installs the Datadog Heroku Agent and starts the Agent and trace-agent when
a dyno boots. Applications keep sending traces to the local Agent, which is the
same path used by the classic Datadog Heroku buildpack.

Classic buildpacks are out of scope. Cedar apps should keep using
[DataDog/heroku-buildpack-datadog](https://github.com/DataDog/heroku-buildpack-datadog).

The Heroku Agent package is published for amd64 only.

## Usage

Point `project.toml` at a published `.cnb` package. Put this buildpack before
the language buildpacks.

```toml
[_]
schema-version = "0.2"

[[io.buildpacks.group]]
id = "heroku/deb-packages"

[[io.buildpacks.group]]
id = "diggle-jp/datadog"
uri = "https://github.com/diggle-jp/heroku-buildpack-datadog/releases/download/v0.1.0/datadog-linux-amd64.cnb"

[[io.buildpacks.group]]
id = "heroku/ruby"

[[io.buildpacks.group]]
id = "heroku/procfile"
```

The app needs `DD_API_KEY` at runtime. `DD_SITE` selects the Datadog site.
The Agent does not start when `DD_API_KEY` is unset or `DISABLE_DATADOG_AGENT`
is set.

Fir log collection is separate from this buildpack. HTTPS log drains are a
Cedar feature. On Fir, send logs with a telemetry drain.

## Agent version

The default Agent version and SHA-256 digest are in `agent-version`.
Cloud Native Buildpack builds do not receive Heroku config vars unless the app
enables build-time config vars. To install another version, set both
`DD_AGENT_VERSION` and `DD_AGENT_SHA256` for the build.

The package is downloaded from:

```text
https://apt.datadoghq.com/pool/d/da/datadog-heroku-agent_$DD_AGENT_VERSION_amd64.deb
```

## Runtime

The buildpack stores the Agent in a launch layer. At process start, `exec.d`
writes Agent config, logs, and the APM socket under `/tmp/datadog`, then starts
the Agent and trace-agent in the background. The trace receiver stays on
`localhost:8126`.

Optional runtime settings match the classic buildpack where they still apply:

- `DD_DYNO_HOST=true` sets the hostname to `$HEROKU_APP_NAME.$DYNO`
- `DD_TAGS` adds tags
- `DD_DISABLE_HOST_METRICS=true` disables host checks
- `DD_APM_ENABLED=false` skips the trace-agent
- `DD_ENABLE_HEROKU_POSTGRES=true` configures the Postgres check from `DATABASE_URL`
- `DD_ENABLE_HEROKU_REDIS=true` configures the Redis check from `REDIS_URL`
- `$CNB_APP_DIR/datadog` can provide `conf.d`, `checks.d`, and `prerun.sh`

## Publishing

Use a clean checkout so the archive does not include `.git`.

```bash
pack buildpack package datadog-linux-amd64.cnb --config ./package.toml --format file
```

Create a GitHub Release for a new tag, attach the `.cnb` file, then update each
app's `project.toml` `uri`. Keep `buildpack.toml` `version` aligned with the
release tag without the leading `v`.

## Tests

```bash
test/cnb_test.bash
```

The test downloads the pinned Heroku Agent package.
