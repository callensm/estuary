<div align="center">
  <h1>Estuary</h1>

  <p>Self-hosted real-time Solana program log, account, and Anchor event streamer.</p>

  <p>
    <a href="https://github.com/callensm/estuary/releases"><img alt="GitHub Release" src="https://img.shields.io/github/v/release/callensm/estuary"></a>
    <a href="LICENSE"><img alt="GitHub License" src="https://img.shields.io/github/license/callensm/estuary?color=blue"></a>
    <a href="https://github.com/callensm/estuary/actions/workflows/ci.yaml"><img alt="GitHub Actions Workflow Status" src="https://img.shields.io/github/actions/workflow/status/callensm/estuary/ci.yaml"></a>
    <a href="https://hub.docker.com/r/mcallens/estuary"><img alt="Docker Pulls" src="https://img.shields.io/docker/pulls/mcallens/estuary"></a>
    <a href="https://github.com/callensm/estuary/releases"><img alt="GitHub Releases" src="https://img.shields.io/github/downloads/callensm/estuary/total?label=releases"></a>
  </p>
</div>

Subscribes over standard RPC websockets and fans out to stdout, files, webhooks, SQS, Pub/Sub, and RabbitMQ.

## Why estuary

Estuary is a single binary you run next to your app. It connects to any Solana RPC websocket and:

- Subscribes with `logsSubscribe` and `programSubscribe` (no Geyser plugin, no validator access, no paid streaming product required). An `accountSubscribe` path exists in the client but is not wired up from the config file in v0.2.1.
- Parses program log lines into an invocation tree, including CPI children, compute-unit usage, and `Program log:` / `Program data:` payloads
- Decodes Anchor events and account state with Borsh when you give it an IDL
- Writes each notification to one or more configured sinks at the same time

It is live-tail only. There is no historical backfill or replay. Latency and reliability are those of the RPC websocket you point it at, which is typically slower and less durable than a Geyser stream.

Yellowstone gRPC and Helius LaserStream sit closer to the validator and are a better fit when you need lower latency, replay, or a managed SLA. Carbon is a Rust indexing framework on top of Yellowstone, for writing your own pipelines. Estuary is the opposite tradeoff: a config file and a process, on the same JSON-RPC websockets every RPC already exposes.

## Quickstart

You need a config file and an IDL file. The IDL is loaded at startup even if you only want raw logs; a stub with empty `accounts`, `events`, and `types` arrays is enough to boot. Keys live at the top level of the YAML (there is no `estuary:` wrapper).

Create two files in the current directory:

`.estuaryrc.yaml`:

```yaml
ws_url: wss://api.devnet.solana.com
commitment: confirmed

program:
  # System Program. Noisy, but a reliable way to see traffic on devnet.
  # Replace with your program id once this is running.
  id: "11111111111111111111111111111111"
  idl: ./idl.json
  account_notifications: "11111111111111111111111111111111"
  log_notifications: true
  program_notifications: false

sinks:
  - type: stdout
    format: json
```

`idl.json`:

```json
{
  "name": "stub",
  "accounts": [],
  "events": [],
  "types": []
}
```

`log_notifications` and `program_notifications` default to `false` if omitted, so the process would subscribe to nothing. Public devnet may rate-limit; use your own RPC websocket if that happens. For Docker, `idl` must be a path that exists inside the container (the `./idl.json` in the example works because the working directory is the mounted folder).

### Docker

Image: [`mcallens/estuary:0.2.1`](https://hub.docker.com/r/mcallens/estuary). The container working directory is `/estuary` and the default command is `bin/estuary start`, which stays in the foreground.

```bash
docker run --rm \
  -v "$(pwd):/work:ro" \
  -w /work \
  mcallens/estuary:0.2.1
```

Or set the path explicitly: `-e ESTUARY_CONFIG=/work/.estuaryrc.yaml`.

### Release binary

v0.2.1 ships `linux-amd64`, `linux-arm64`, and `macos-arm64` tarballs (no macOS Intel or Windows build). Each has a matching `.sha256` file.

```bash
# Pick the asset for your platform:
#   estuary-0.2.1-linux-amd64.tar.gz
#   estuary-0.2.1-linux-arm64.tar.gz
#   estuary-0.2.1-macos-arm64.tar.gz
ASSET=estuary-0.2.1-linux-amd64.tar.gz
BASE=https://github.com/callensm/estuary/releases/download/v0.2.1

curl -sSLO "$BASE/$ASSET" -sSLO "$BASE/$ASSET.sha256"
sha256sum -c "$ASSET.sha256"          # macOS: shasum -a 256 -c "$ASSET.sha256"

mkdir estuary && tar -xzf "$ASSET" -C estuary
cp .estuaryrc.yaml idl.json estuary/
cd estuary
./bin/estuary start
```

The tarball unpacks `bin/`, `erts-*/`, `lib/`, and `releases/` into the target directory. Config is resolved from the process working directory unless you set `ESTUARY_CONFIG`.

### Build from source

Requires Elixir 1.20 (~> 1.20 in `mix.exs`) and OTP 29 (the versions used in CI).

```bash
git clone https://github.com/callensm/estuary.git
cd estuary
# Put .estuaryrc.yaml and idl.json in this directory, or set ESTUARY_CONFIG.
mix deps.get
mix run --no-halt
```

For a production release from source:

```bash
MIX_ENV=prod mix deps.get
MIX_ENV=prod mix release
# Run from the directory that contains .estuaryrc.yaml:
_build/prod/rel/estuary/bin/estuary start
```

### Example output

Illustrative `stdout` JSON for one `logsNotification`. Field names and nesting match the encoded structs; values are placeholders, not a recorded transaction.

```json
{
  "error": null,
  "invocations": [
    {
      "program_id": "ComputeBudget111111111111111111111111111111",
      "depth": 1,
      "status": "success",
      "anchor_events": [],
      "data": [],
      "error": null,
      "children": [],
      "compute_units_consumed": null,
      "compute_units_limit": null,
      "logs": []
    },
    {
      "program_id": "YourProgramId11111111111111111111111111111",
      "depth": 1,
      "status": "success",
      "anchor_events": [
        {
          "event": "SomeEvent",
          "fields": {
            "amount": 100
          }
        }
      ],
      "data": [],
      "error": null,
      "children": [
        {
          "program_id": "11111111111111111111111111111111",
          "depth": 2,
          "status": "success",
          "anchor_events": [],
          "data": [],
          "error": null,
          "children": [],
          "compute_units_consumed": null,
          "compute_units_limit": null,
          "logs": []
        }
      ],
      "compute_units_consumed": 17114,
      "compute_units_limit": 199850,
      "logs": ["Instruction: CreateInstall"]
    }
  ],
  "raw_logs": [
    "Program ComputeBudget111111111111111111111111111111 invoke [1]",
    "Program ComputeBudget111111111111111111111111111111 success",
    "Program YourProgramId11111111111111111111111111111 invoke [1]",
    "Program log: Instruction: CreateInstall",
    "Program 11111111111111111111111111111111 invoke [2]",
    "Program 11111111111111111111111111111111 success",
    "Program YourProgramId11111111111111111111111111111 consumed 17114 of 199850 compute units",
    "Program YourProgramId11111111111111111111111111111 success"
  ],
  "signature": "SIGNATURE_PLACEHOLDER",
  "slot": 12345678
}
```

`anchor_events` is filled when an IDL is configured and a `Program data:` line matches an event discriminator. Raw `Program data:` bytes in `data` are encoded by Jason as a UTF-8 string when valid, otherwise as an array of integers. A `programNotification` / `accountNotification` uses a different shape: `pubkey`, `owner`, `slot`, `space`, `data` (a two-element `[base64, "base64"]` array), and `anchor_state`.

With `format: pretty` (log notifications only):

```
[slot 12345678] SIGNATURE_PLACEHOLDER error=nil invocations=2
```

## Configuration

Estuary reads YAML from, in order: the file in `ESTUARY_CONFIG` (if that path exists), `.estuaryrc.yaml`, or `.estuaryrc.yml`, all relative to the process working directory unless the path is absolute. A config file is required: `ws_url` and `program.id` must be present in the YAML or startup fails validation. Environment variables fill in some omitted optional keys and can select a sink when `sinks` is omitted. They do not override a value already set in the file.

### Top-level and program

| Key | Env var | Required | Default | Notes |
| --- | --- | --- | --- | --- |
| *(file path)* | `ESTUARY_CONFIG` | no | `.estuaryrc.yaml` or `.estuaryrc.yml` in the cwd | Absolute or relative path to the YAML file. Used only if the file exists. |
| `ws_url` | `ESTUARY_WS_URL` | yes, in the YAML | `ws://127.0.0.1:8900` (code default; unused unless the key is present but empty, which validation rejects) | Solana RPC websocket. `ws://` or `wss://`. Because the key is required in the file, the env var is not a substitute for putting `ws_url` in YAML. |
| `commitment` | `ESTUARY_COMMITMENT` | no | `confirmed` | `processed`, `confirmed`, or `finalized`. Env is used only when the YAML key is omitted. |
| `program.id` | — | yes | — | Base-58 program address. Used as the `mentions` filter for `logsSubscribe` and as the argument to `programSubscribe`. |
| `program.idl` | — | yes in practice | — | Path to an Anchor IDL JSON file. The README used to call this optional, but `Idl.load!` is always called and a missing path will crash startup. Use a stub IDL if you have none. |
| `program.log_notifications` | — | no | `false` | When `true`, subscribe via `logsSubscribe`. |
| `program.program_notifications` | — | no | `false` | When `true`, subscribe via `programSubscribe` for accounts owned by `program.id`. |
| `program.account_notifications` | — | — | — | Appears in the sample YAML and in the websocket client (`accountSubscribe` when the value is a pubkey string). **Not loaded from config in v0.2.1**, so setting it has no effect. |
| `sinks` | `ESTUARY_SINK_TYPE` (when `sinks` is omitted or empty) | one sink required | `stdout` if `sinks` is omitted | List of sink maps. Must include at least one entry, or set `ESTUARY_SINK_TYPE` to `stdout`, `file`, `webhook`, `sqs`, `pubsub`, or `rabbitmq` and use the per-sink env vars below. |

### Sinks

Each sink is a list item with `type` and type-specific options. You can configure several at once. A sink that fails to start is logged and does not take down the others; a failed delivery is logged and dropped.

#### `stdout`

Writes one notification per line to standard output.

| Option | Env var | Required | Default | Notes |
| --- | --- | --- | --- | --- |
| `format` | `ESTUARY_STDOUT_FORMAT` | no | `json` | `json` or `pretty`. `pretty` prints `slot`, `signature`, `error`, and invocation count. It assumes a log notification and will crash on program or account notifications. |

#### `file`

Appends one JSON object per line to a file. Parent directories are created if needed.

| Option | Env var | Required | Default | Notes |
| --- | --- | --- | --- | --- |
| `path` | `ESTUARY_FILE_PATH` | yes (YAML) | `./events.jsonl` (env-only default) | Must end in `jsonl`. A `.json` path is rejected. |

#### `webhook`

HTTP POSTs each notification as `application/json`.

| Option | Env var | Required | Default | Notes |
| --- | --- | --- | --- | --- |
| `url` | `ESTUARY_WEBHOOK_URL` | yes | — | Destination URL. |
| `timeout_ms` | `ESTUARY_WEBHOOK_TIMEOUT_MS` | no | `5000` | Applied as the receive timeout. |
| `headers` | — | no | — | Extra header map, e.g. `Authorization: Bearer …`. Always sent in addition to `content-type: application/json`. Not available via env. |

Non-2xx responses and transport errors are logged and the event is dropped. There is no retry.

#### `sqs`

Sends the JSON payload with `SendMessage`. Works with AWS SQS and compatible queues (for example ElasticMQ) when `endpoint_url` is set.

| Option | Env var | Required | Default | Notes |
| --- | --- | --- | --- | --- |
| `queue_url` | `ESTUARY_SQS_QUEUE_URL` | yes | — | Queue URL. |
| `region` | `ESTUARY_SQS_REGION` | no | — | AWS region, or a stand-in such as `elasticmq`. |
| `endpoint_url` | `ESTUARY_SQS_ENDPOINT_URL` | no | — | Custom endpoint for local or compatible queues. |

Credentials come from the usual ExAws / AWS environment, not from this file.

#### `pubsub`

Publishes to a Google Cloud Pub/Sub topic over HTTP.

| Option | Env var | Required | Default | Notes |
| --- | --- | --- | --- | --- |
| `project_id` | `ESTUARY_PUBSUB_PROJECT_ID` or `GCP_PROJECT` | yes | — | GCP project. |
| `topic` | `ESTUARY_PUBSUB_TOPIC` | yes | — | Topic id (not the full resource name). |
| `credentials_file` | `GOOGLE_APPLICATION_CREDENTIALS` | no in the schema; needed in practice | — | Path to a JSON file. The client reads this file and expects an `access_token` field. That is not a standard GCP service-account JSON document, and a static token will expire. |
| `host` | `ESTUARY_PUBSUB_HOST` | no | `https://pubsub.googleapis.com` | Override for the emulator, e.g. `http://localhost:8085`. |

Prefer YAML for Pub/Sub in v0.2.1. The env-var path currently builds option keys as atoms, while the sink reads string keys.

#### `rabbitmq`

Publishes JSON to a queue (default exchange) or to a named exchange with a routing key. The connection is declared at startup.

| Option | Env var | Required | Default | Notes |
| --- | --- | --- | --- | --- |
| `url` | `ESTUARY_RABBITMQ_URL` | no | — | Full AMQP URL. If set, it is used instead of the discrete connection fields. |
| `host` | `ESTUARY_RABBITMQ_HOST` | no | `localhost` | Used when `url` is not set. |
| `port` | `ESTUARY_RABBITMQ_PORT` | no | `5672` | |
| `username` | `ESTUARY_RABBITMQ_USERNAME` | no | `guest` | |
| `password` | `ESTUARY_RABBITMQ_PASSWORD` | no | `guest` | |
| `vhost` | `ESTUARY_RABBITMQ_VHOST` | no | `/` | |
| `queue` | `ESTUARY_RABBITMQ_QUEUE` | one of `queue`, or `exchange` + `routing_key` | — | Publishes to this queue via the default exchange. |
| `exchange` | `ESTUARY_RABBITMQ_EXCHANGE` | see above | — | Requires `routing_key`. |
| `exchange_type` | `ESTUARY_RABBITMQ_EXCHANGE_TYPE` | no | `topic` (when using an exchange) | `direct`, `topic`, `fanout`, or `headers`. |
| `routing_key` | `ESTUARY_RABBITMQ_ROUTING_KEY` | required with `exchange` | — | |
| `durable` | `ESTUARY_RABBITMQ_DURABLE` | no | `true` | Used when declaring the queue or exchange. |
| `declare` | `ESTUARY_RABBITMQ_DECLARE` | no | `true` | When `true`, the queue or exchange is declared on startup. |

## Roadmap

Possible next work, not scheduled:

- Kafka sink (mentioned in the sink behaviour module, not implemented)
- Postgres sink
- Multiple program ids (and multiple account subscriptions) in one process
- Optional Yellowstone gRPC / LaserStream source alongside RPC websockets
- Websocket reconnect on disconnect (the client currently logs the drop and does not resubscribe)

## Contributing

Bug reports and patches are welcome. Look at issues labeled [`good first issue`](https://github.com/callensm/estuary/issues?q=is%3Aissue+is%3Aopen+label%3A%22good+first+issue%22) if you want a bounded starting point. Please open an issue before taking on something larger.

CI runs `mix compile --warnings-as-errors` and `mix test --no-start` on Elixir 1.20 / OTP 29.

## License

Copyright 2026 [Matthew Callens](https://github.com/callensm)

Licensed under the Apache License, Version 2.0. See [LICENSE](LICENSE).
