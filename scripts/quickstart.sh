#!/usr/bin/env bash
# LiteArm Robot Client quick start.
#
# Starts an installed client without prompting when a configuration exists.
# If no configuration exists, provisions one non-interactively from flags or a
# private env file. Secrets are never printed.
#
# Usage:
#   sudo ./quickstart.sh                     # reuse /etc/litearm/config.local.json
#   sudo ./quickstart.sh --config my.json    # install a prepared config, then start
#   sudo ./quickstart.sh --env-file quickstart.env
#   sudo ./quickstart.sh --foreground        # run in the foreground (debugging)
#   sudo ./quickstart.sh --help
set -euo pipefail
umask 077

PREFIX=${LITEARM_PREFIX:-/opt/litearm-robot-client}
ETC=${LITEARM_ETC:-/etc/litearm}
STATE=${LITEARM_STATE:-/var/lib/litearm}
SERVICE=${LITEARM_SERVICE:-litearm-robot-client}
LITEARM_BIN=${LITEARM_BIN:-litearm}
CONFIG_PATH="$ETC/config.local.json"

CONFIG_SRC=
ENV_FILE=
FOREGROUND=0
RUN_DOCTOR=1
ENABLE_MOTION=0
FORCE=0

OPT_ROBOT_ID=
OPT_MQTT_HOST=
OPT_MQTT_PORT=
OPT_MQTT_USERNAME=
OPT_MQTT_PASSWORD_FILE=
OPT_GRIPPER=
OPT_CAMERA=
OPT_SKIP_CAMERA_CHECK=0

die() {
  printf 'quickstart: %s\n' "$*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: quickstart.sh [options]

Reuse an existing configuration (no prompts):
  --config FILE          install FILE as the client configuration, then start
  --foreground           run in the foreground instead of systemd
  --skip-doctor          skip `litearm doctor`
  --enable-motion        turn on startup hold and remote motion
                         (complete the safety check first)
  --force                re-provision even if a configuration exists
  -h, --help             show this help

Provision a new configuration with an env file or flags:
  --env-file FILE        read LITEARM_* values from FILE
  --robot-id ID          device ID from the registration page
  --mqtt-host HOST       MQTT broker host
  --mqtt-port PORT       MQTT broker port (default 1883)
  --mqtt-username USER   MQTT username
  --mqtt-password-file FILE
                         read the MQTT password from FILE
  --gripper              a LiteGrip gripper is fitted
  --no-gripper           no gripper (seven joint fields)
  --camera SELECTOR      camera selector (default auto)
  --skip-camera-check    write the config without resolving a camera

Environment variables:
  LITEARM_ROBOT_ID, LITEARM_MQTT_HOST, LITEARM_MQTT_PORT,
  LITEARM_MQTT_USERNAME, LITEARM_MQTT_PASSWORD, LITEARM_MQTT_PASSWORD_FILE,
  LITEARM_GRIPPER, LITEARM_CAMERA, LITEARM_TASK_INSTRUCTION, LITEARM_MODEL_URL,
  LITEARM_MODEL_PROTOCOL, LITEARM_MODEL_FAMILY, LITEARM_MODEL_TOKEN,
  LITEARM_MODEL_TOKEN_FILE, LITEARM_VIDEO_HOST, LITEARM_VIDEO_URL,
  LITEARM_ENABLE_MOTION, LITEARM_SKIP_CAMERA_CHECK.
  LITEARM_PREFIX, LITEARM_ETC, LITEARM_STATE, LITEARM_SERVICE and
  LITEARM_BIN override the installed paths and command.

Examples:
  sudo ./quickstart.sh --env-file quickstart.env
  sudo LITEARM_MQTT_PASSWORD_FILE=/root/mqtt.pass ./quickstart.sh \
      --robot-id 80B21061 --mqtt-host mqtt.example.com \
      --mqtt-username device-user --no-gripper
EOF
}

parse_env_file() {
  local file=$1 line key value
  [[ -f $file ]] || die "env file not found: $file"
  while IFS= read -r line || [[ -n $line ]]; do
    line=${line%$'\r'}
    [[ $line =~ ^[[:space:]]*(#|$) ]] && continue
    [[ $line == *=* ]] || die "invalid line in $file (expected KEY=VALUE): $line"
    key=${line%%=*}
    value=${line#*=}
    [[ $key == LITEARM_* ]] || die "only LITEARM_* keys are allowed in $file: $key"
    [[ $key =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || die "invalid variable name in $file: $key"
    case $value in
      \"*\") value=${value:1:${#value}-2} ;;
      \'*\') value=${value:1:${#value}-2} ;;
    esac
    printf -v "$key" '%s' "$value"
    export "${key?}"
  done < "$file"
}

app_python() {
  local root
  root=$(readlink -f "$PREFIX/current" 2>/dev/null || true)
  if [[ -n $root && -x $root/.venv/bin/python ]]; then
    printf '%s\n' "$root/.venv/bin/python"
    return
  fi
  command -v python3 || true
}

validate_config() {
  local file=$1 py
  py=$(app_python)
  [[ -n $py ]] || die "cannot validate $file: no Python runtime found"
  "$py" - "$file" <<'PY'
import json
import sys

path = sys.argv[1]
try:
    with open(path, encoding="utf-8") as handle:
        config = json.load(handle)
except Exception as exc:  # noqa: BLE001 - CLI boundary
    raise SystemExit(f"invalid JSON: {exc}")
if not isinstance(config, dict):
    raise SystemExit("configuration must be a JSON object")

robot = config.get("robot") if isinstance(config.get("robot"), dict) else {}
mqtt = config.get("mqtt") if isinstance(config.get("mqtt"), dict) else {}
missing = [f"robot.{key}" for key in ("id",) if not robot.get(key)]
missing += [
    f"mqtt.{key}"
    for key in ("broker_host", "robot_id", "username", "password")
    if not mqtt.get(key)
]
if missing:
    raise SystemExit("missing required fields: " + ", ".join(missing))
if robot.get("id") != mqtt.get("robot_id"):
    raise SystemExit("robot.id and mqtt.robot_id must match")
PY
}

provision() {
  local args=(setup --non-interactive)
  args+=(
    --robot-id "$ROBOT_ID"
    --mqtt-host "$MQTT_HOST"
    --mqtt-port "$MQTT_PORT"
    --mqtt-username "$MQTT_USERNAME"
    --camera "$CAMERA"
  )
  if (( GRIPPER )); then
    args+=(--gripper)
  else
    args+=(--no-gripper)
  fi
  if (( SKIP_CAMERA_CHECK )); then
    args+=(--skip-camera-check)
  fi
  [[ -n $TASK_INSTRUCTION ]] && args+=(--task-instruction "$TASK_INSTRUCTION")
  [[ -n $MODEL_URL ]] && args+=(--model-url "$MODEL_URL")
  [[ -n $MODEL_PROTOCOL ]] && args+=(--model-protocol "$MODEL_PROTOCOL")
  [[ -n $MODEL_FAMILY ]] && args+=(--model-family "$MODEL_FAMILY")
  [[ -n $VIDEO_HOST ]] && args+=(--video-host "$VIDEO_HOST")
  [[ -n $VIDEO_URL ]] && args+=(--video-url "$VIDEO_URL")
  if (( FORCE )); then
    args+=(--force)
  fi
  if (( ENABLE_MOTION )); then
    args+=(--enable-motion)
  fi
  args+=(--mqtt-password-stdin)

  if [[ -n $MODEL_TOKEN ]]; then
    args+=(--model-token-stdin)
    "$LITEARM_BIN" "${args[@]}" <<< "$MQTT_PASSWORD"$'\n'"$MODEL_TOKEN"
  else
    "$LITEARM_BIN" "${args[@]}" <<< "$MQTT_PASSWORD"
  fi
}

# ---- argument parsing -------------------------------------------------------

while [[ $# -gt 0 ]]; do
  case $1 in
    --config)
      [[ $# -ge 2 ]] || die "--config requires a file"
      CONFIG_SRC=$2
      shift 2
      ;;
    --config=*)
      CONFIG_SRC=${1#*=}
      shift
      ;;
    --env-file)
      [[ $# -ge 2 ]] || die "--env-file requires a file"
      ENV_FILE=$2
      shift 2
      ;;
    --env-file=*)
      ENV_FILE=${1#*=}
      shift
      ;;
    --foreground)
      FOREGROUND=1
      shift
      ;;
    --skip-doctor)
      RUN_DOCTOR=0
      shift
      ;;
    --enable-motion)
      ENABLE_MOTION=1
      shift
      ;;
    --force)
      FORCE=1
      shift
      ;;
    --robot-id)
      OPT_ROBOT_ID=${2:?--robot-id requires a value}
      shift 2
      ;;
    --mqtt-host)
      OPT_MQTT_HOST=${2:?--mqtt-host requires a value}
      shift 2
      ;;
    --mqtt-port)
      OPT_MQTT_PORT=${2:?--mqtt-port requires a value}
      shift 2
      ;;
    --mqtt-username)
      OPT_MQTT_USERNAME=${2:?--mqtt-username requires a value}
      shift 2
      ;;
    --mqtt-password-file)
      OPT_MQTT_PASSWORD_FILE=${2:?--mqtt-password-file requires a file}
      shift 2
      ;;
    --gripper)
      OPT_GRIPPER=1
      shift
      ;;
    --no-gripper)
      OPT_GRIPPER=0
      shift
      ;;
    --camera)
      OPT_CAMERA=${2:?--camera requires a value}
      shift 2
      ;;
    --skip-camera-check)
      OPT_SKIP_CAMERA_CHECK=1
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      die "unknown argument: $1 (see --help)"
      ;;
  esac
done

if [[ -n $ENV_FILE ]]; then
  parse_env_file "$ENV_FILE"
fi

# Re-read path overrides that may come from the env file.
PREFIX=${LITEARM_PREFIX:-$PREFIX}
ETC=${LITEARM_ETC:-$ETC}
STATE=${LITEARM_STATE:-$STATE}
SERVICE=${LITEARM_SERVICE:-$SERVICE}
CONFIG_PATH="$ETC/config.local.json"

# ---- resolve values ---------------------------------------------------------

ROBOT_ID=${OPT_ROBOT_ID:-${LITEARM_ROBOT_ID:-}}
MQTT_HOST=${OPT_MQTT_HOST:-${LITEARM_MQTT_HOST:-}}
MQTT_PORT=${OPT_MQTT_PORT:-${LITEARM_MQTT_PORT:-1883}}
MQTT_USERNAME=${OPT_MQTT_USERNAME:-${LITEARM_MQTT_USERNAME:-}}
MQTT_PASSWORD=${LITEARM_MQTT_PASSWORD:-}
MQTT_PASSWORD_FILE=${OPT_MQTT_PASSWORD_FILE:-${LITEARM_MQTT_PASSWORD_FILE:-}}
MODEL_TOKEN=${LITEARM_MODEL_TOKEN:-}
MODEL_TOKEN_FILE=${LITEARM_MODEL_TOKEN_FILE:-}
CAMERA=${OPT_CAMERA:-${LITEARM_CAMERA:-auto}}
TASK_INSTRUCTION=${LITEARM_TASK_INSTRUCTION:-}
MODEL_URL=${LITEARM_MODEL_URL:-}
MODEL_PROTOCOL=${LITEARM_MODEL_PROTOCOL:-}
MODEL_FAMILY=${LITEARM_MODEL_FAMILY:-}
VIDEO_HOST=${LITEARM_VIDEO_HOST:-}
VIDEO_URL=${LITEARM_VIDEO_URL:-}
SKIP_CAMERA_CHECK=${OPT_SKIP_CAMERA_CHECK:-${LITEARM_SKIP_CAMERA_CHECK:-0}}

if [[ -z $MQTT_PASSWORD && -n $MQTT_PASSWORD_FILE ]]; then
  [[ -r $MQTT_PASSWORD_FILE ]] || die "cannot read $MQTT_PASSWORD_FILE"
  MQTT_PASSWORD=$(<"$MQTT_PASSWORD_FILE")
fi
if [[ -z $MODEL_TOKEN && -n $MODEL_TOKEN_FILE ]]; then
  [[ -r $MODEL_TOKEN_FILE ]] || die "cannot read $MODEL_TOKEN_FILE"
  MODEL_TOKEN=$(<"$MODEL_TOKEN_FILE")
fi

GRIPPER=${OPT_GRIPPER:-${LITEARM_GRIPPER:-0}}
case ${GRIPPER,,} in
  1 | y | yes | true) GRIPPER=1 ;;
  0 | n | no | false | '') GRIPPER=0 ;;
  *) die "LITEARM_GRIPPER/--gripper must be 0 or 1 (got: $GRIPPER)" ;;
esac

if [[ ${LITEARM_ENABLE_MOTION:-0} == 1 ]]; then
  ENABLE_MOTION=1
fi
if [[ ${LITEARM_SKIP_CAMERA_CHECK:-0} == 1 ]]; then
  SKIP_CAMERA_CHECK=1
fi

# ---- preconditions ----------------------------------------------------------

(( EUID == 0 )) || die "run with sudo (writes $ETC and controls $SERVICE)"
command -v "$LITEARM_BIN" >/dev/null 2>&1 \
  || die "litearm not found; install the package first (sudo ./install.sh)"

# Follow the paths reported by the installed CLI so custom installs work.
cli_info=$("$LITEARM_BIN" version 2>/dev/null || true)
while IFS= read -r line; do
  case $line in
    "config: "*) CONFIG_PATH=${line#config: } ;;
    "prefix: "*) PREFIX=${line#prefix: } ;;
  esac
done <<< "$cli_info"
ETC=$(dirname "$CONFIG_PATH")

# ---- configuration ----------------------------------------------------------

PROVISIONED=0
if [[ -n $CONFIG_SRC ]]; then
  [[ -f $CONFIG_SRC ]] || die "configuration not found: $CONFIG_SRC"
  validate_config "$CONFIG_SRC"
  install -d -m 0755 "$ETC"
  if [[ -f $CONFIG_PATH ]] \
    && [[ $(readlink -f "$CONFIG_SRC") != $(readlink -f "$CONFIG_PATH") ]]; then
    backup="$CONFIG_PATH.bak.$(date +%Y%m%d%H%M%S)"
    cp -p "$CONFIG_PATH" "$backup"
    chmod 600 "$backup"
    echo "backed up existing configuration to $backup"
  fi
  if [[ $(readlink -f "$CONFIG_SRC") != $(readlink -f "$CONFIG_PATH") ]]; then
    install -m 0600 "$CONFIG_SRC" "$CONFIG_PATH"
  fi
  chown litearm:litearm "$CONFIG_PATH" 2>/dev/null || true
  echo "using configuration: $CONFIG_PATH"
elif [[ -f $CONFIG_PATH ]] && (( ! FORCE )); then
  echo "using existing configuration: $CONFIG_PATH"
else
  if [[ -z $ROBOT_ID || -z $MQTT_HOST || -z $MQTT_USERNAME || -z $MQTT_PASSWORD ]]; then
    cat >&2 <<EOF
quickstart: no configuration at $CONFIG_PATH and no provisioning values.
Provide one of:
  --config FILE
  --env-file FILE   (start from scripts/quickstart.env.example)
  --robot-id ... --mqtt-host ... --mqtt-username ... plus
  LITEARM_MQTT_PASSWORD or --mqtt-password-file ...
or run 'sudo litearm setup' once.
EOF
    exit 2
  fi
  echo "writing configuration to $CONFIG_PATH"
  provision
  PROVISIONED=1
fi

[[ -f $CONFIG_PATH ]] || die "configuration was not written: $CONFIG_PATH"
perm=$(stat -c '%a' "$CONFIG_PATH")
if [[ $perm != 600 ]]; then
  echo "tightening $CONFIG_PATH permissions from $perm to 600"
  chmod 600 "$CONFIG_PATH"
fi
chown litearm:litearm "$CONFIG_PATH" 2>/dev/null || true

if (( ENABLE_MOTION )) && (( ! PROVISIONED )); then
  "$LITEARM_BIN" setup --enable-motion
fi

# ---- checks and start -------------------------------------------------------

if (( RUN_DOCTOR )); then
  "$LITEARM_BIN" doctor \
    || die "doctor reported FAIL; fix the failures or rerun with --skip-doctor"
fi

if (( ENABLE_MOTION )); then
  cat >&2 <<'EOF'

WARNING: motion gates are ON. The arm will enable at startup and remote
motion is allowed. Keep the workspace clear and the physical emergency stop
within reach. MQTT disconnect is not an emergency stop.
EOF
fi

if (( FOREGROUND )); then
  if systemctl is-active --quiet "$SERVICE" 2>/dev/null; then
    echo "stopping $SERVICE to release the robot serial port"
    systemctl stop "$SERVICE"
  fi
  APP_ROOT=$(readlink -f "$PREFIX/current" 2>/dev/null) \
    || die "cannot resolve $PREFIX/current; install the package first"
  [[ -x $APP_ROOT/.venv/bin/python ]] \
    || die "client runtime not found under $APP_ROOT"
  RUN=()
  if id litearm >/dev/null 2>&1; then
    RUN=(runuser -u litearm --)
  fi
  echo "starting in the foreground; press Ctrl+C to stop"
  cd "$APP_ROOT"
  exec "${RUN[@]}" env \
    PYTHONNOUSERSITE=1 \
    PYTHONUNBUFFERED=1 \
    HOME="$STATE" \
    PATH="$APP_ROOT/.runtime-bin:$PATH" \
    "$APP_ROOT/.venv/bin/python" \
    -m adb_robot_client.cli --config_path "$CONFIG_PATH"
fi

echo "starting $SERVICE"
systemctl enable --now "$SERVICE"
sleep 1
"$LITEARM_BIN" status || true
echo
echo "quick start complete: config=$CONFIG_PATH service=$SERVICE"
