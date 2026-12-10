#!/usr/bin/env bash
# Read-only pre-hardware checks for the LiteArm isomorphic teleop collection
# mode. This script never opens the arm serial port, gripper CAN buses, or
# cameras; it inspects files, configuration, packages, and ports only.
set -uo pipefail

MIN_CLIENT_VERSION="0.5.0"
EXPECTED_REFERENCE_COMMIT="316355cc17ad9a7dc6084a6ce4fff18989d26866"
EXPECTED_TELEOP_COMMIT="975e337f30ee6a390079f1e88e8c0c26d72c0405"
DEFAULT_CONFIG="/etc/litearm/config.local.json"
DEFAULT_REFERENCE_ROOT="/opt/litearm/reference/lerobot_robot_litearm"
SERVICE="litearm-robot-client"

CONFIG=""
REFERENCE_ROOT=""
SCHEMA_PYTHON=""
STRICT=0
ALLOW_OLD_CLIENT=0
FAILS=0
WARNS=0
DECODE_OUT=""
DECODE_ERR=""

usage() {
  cat <<'EOF'
Usage: preflight-teleop-host.sh [options]

Check a host before connecting the arms for isomorphic teleop collection.
The script is read-only: it does not open serial, CAN, or camera devices.

  --config PATH          Client configuration (default: the path reported by
                         `litearm version`, usually
                         /etc/litearm/config.local.json)
  --reference-root DIR   Pinned lerobot_robot_litearm checkout
                         (default: /opt/litearm/reference/lerobot_robot_litearm)
  --schema-python PATH   Python that can import adb_robot_client.config_file.
                         Defaults to the installed client virtualenv.
  --strict               Treat warnings as failures (use on hardware day)
  --allow-old-client     Downgrade the client version check to a warning.
                         Development use only; 0.5.0 is required for collection.
  -h, --help             Show this help

Exit status: 0 when no FAIL remains, 1 when a FAIL remains (or a WARN with
--strict). Warnings are expected before hardware is attached.
EOF
}

section() {
  printf '\n== %s ==\n' "$1"
}

pass() {
  printf 'PASS  %s\n' "$1"
}

warn() {
  WARNS=$((WARNS + 1))
  printf 'WARN  %s\n' "$1"
}

fail() {
  FAILS=$((FAILS + 1))
  printf 'FAIL  %s\n' "$1"
}

info() {
  printf '      %s\n' "$1"
}

cleanup() {
  if [[ -n "$DECODE_OUT" && -f "$DECODE_OUT" ]]; then
    rm -f "$DECODE_OUT"
  fi
  if [[ -n "$DECODE_ERR" && -f "$DECODE_ERR" ]]; then
    rm -f "$DECODE_ERR"
  fi
  return 0
}
trap cleanup EXIT

while (($#)); do
  case "$1" in
    --config)
      [[ $# -ge 2 ]] || { echo "preflight: --config requires a path" >&2; exit 2; }
      CONFIG="$2"
      shift 2
      ;;
    --config=*)
      CONFIG="${1#*=}"
      shift
      ;;
    --reference-root)
      [[ $# -ge 2 ]] || { echo "preflight: --reference-root requires a path" >&2; exit 2; }
      REFERENCE_ROOT="$2"
      shift 2
      ;;
    --reference-root=*)
      REFERENCE_ROOT="${1#*=}"
      shift
      ;;
    --schema-python)
      [[ $# -ge 2 ]] || { echo "preflight: --schema-python requires a path" >&2; exit 2; }
      SCHEMA_PYTHON="$2"
      shift 2
      ;;
    --schema-python=*)
      SCHEMA_PYTHON="${1#*=}"
      shift
      ;;
    --strict)
      STRICT=1
      shift
      ;;
    --allow-old-client)
      ALLOW_OLD_CLIENT=1
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      echo "preflight: unknown argument: $1 (see --help)" >&2
      exit 2
      ;;
  esac
done

version_ge() {
  [[ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | head -n1)" == "$2" ]]
}

# ---- host ------------------------------------------------------------------

section "Host"
if [[ -r /etc/os-release ]]; then
  # shellcheck disable=SC1091
  . /etc/os-release
  case "${ID:-}:${VERSION_ID:-}" in
    ubuntu:22.04 | ubuntu:24.04 | ubuntu:26.04)
      pass "operating system: ${PRETTY_NAME:-$ID $VERSION_ID}"
      ;;
    ubuntu:*)
      warn "Ubuntu ${VERSION_ID:-unknown} is outside the tested 22.04, 24.04, and 26.04 set"
      ;;
    *)
      fail "unsupported distribution: ${PRETTY_NAME:-unknown}; use Ubuntu 22.04, 24.04, or 26.04 x86_64"
      ;;
  esac
else
  fail "cannot read /etc/os-release"
fi
if [[ "$(uname -m)" == "x86_64" ]]; then
  pass "architecture: x86_64"
else
  fail "unsupported architecture: $(uname -m); the portable package is x86_64"
fi
if ((EUID == 0)); then
  pass "running as root; protected configuration and device files are readable"
else
  warn "not running as root; configuration and device checks may be incomplete (rerun with sudo)"
fi

# ---- client and schema -----------------------------------------------------

section "Client"
CLIENT_VERSION=""
CLIENT_PREFIX="/opt/litearm-robot-client"
CLI_CONFIG="$DEFAULT_CONFIG"
if command -v litearm >/dev/null 2>&1; then
  version_output=$(litearm version 2>/dev/null || true)
  CLIENT_VERSION=$(printf '%s\n' "$version_output" | awk '/^LiteArm Robot Client / {print $NF; exit}')
  prefix_line=$(printf '%s\n' "$version_output" | awk '/^prefix: / {print $2; exit}')
  config_line=$(printf '%s\n' "$version_output" | awk '/^config: / {print $2; exit}')
  [[ -n "$prefix_line" ]] && CLIENT_PREFIX="$prefix_line"
  [[ -n "$config_line" ]] && CLI_CONFIG="$config_line"
  if [[ -n "$CLIENT_VERSION" ]]; then
    if version_ge "$CLIENT_VERSION" "$MIN_CLIENT_VERSION"; then
      pass "client version: $CLIENT_VERSION"
    elif ((ALLOW_OLD_CLIENT)); then
      warn "client version $CLIENT_VERSION is older than $MIN_CLIENT_VERSION; upgrade before hardware (development override in use)"
    else
      fail "client version $CLIENT_VERSION is older than $MIN_CLIENT_VERSION; isomorphic teleop collection is not available"
    fi
  else
    fail "cannot parse the client version from 'litearm version'"
  fi
else
  fail "litearm is not installed; run the Release install.sh first"
fi
[[ -n "$CONFIG" ]] || CONFIG="$CLI_CONFIG"
if [[ -z "$SCHEMA_PYTHON" ]]; then
  SCHEMA_PYTHON="$CLIENT_PREFIX/current/.venv/bin/python"
fi
if [[ -x "$SCHEMA_PYTHON" ]]; then
  pass "schema interpreter: $SCHEMA_PYTHON"
else
  fail "schema interpreter not executable: $SCHEMA_PYTHON (upgrade the client or pass --schema-python)"
fi

# ---- configuration ---------------------------------------------------------

section "Configuration"
if [[ ! -f "$CONFIG" ]]; then
  fail "configuration not found: $CONFIG; install a prepared teleop collection config first"
else
  pass "configuration file: $CONFIG"
  perm=$(stat -c '%a' "$CONFIG" 2>/dev/null || true)
  if [[ "$perm" == "600" ]]; then
    pass "configuration permissions: 0600"
  else
    warn "configuration permissions are ${perm:-unknown}; expected 0600"
  fi
  owner=$(stat -c '%U' "$CONFIG" 2>/dev/null || true)
  if [[ "$owner" == "litearm" ]]; then
    pass "configuration owner: litearm"
  else
    warn "configuration owner is ${owner:-unknown}; expected litearm"
  fi
  if ((EUID == 0)) && id litearm >/dev/null 2>&1; then
    if runuser -u litearm -- test -r "$CONFIG" 2>/dev/null; then
      pass "service user litearm can read the configuration"
    else
      fail "service user litearm cannot read $CONFIG"
    fi
  fi

  placeholders=$(grep -o 'REPLACE_WITH_[A-Z0-9_]*' "$CONFIG" 2>/dev/null | sort -u | tr '\n' ' ')
  if [[ -n "${placeholders// /}" ]]; then
    fail "configuration still contains placeholders: ${placeholders% }"
  else
    pass "no REPLACE_WITH placeholders remain"
  fi

  DECODE_OUT=$(mktemp)
  DECODE_ERR=$(mktemp)
  decode_ok=1
  if [[ ! -x "$SCHEMA_PYTHON" ]]; then
    decode_ok=0
  elif ! "$SCHEMA_PYTHON" - "$CONFIG" "$EXPECTED_REFERENCE_COMMIT" >"$DECODE_OUT" 2>"$DECODE_ERR" <<'PY'
import sys
from pathlib import Path

from adb_robot_client.config_file import load_config

config_path = sys.argv[1]
expected_reference = sys.argv[2]


def emit(kind, message):
    print(f"{kind}\t{message}")


def meta(key, value):
    print(f"META\t{key}\t{'' if value is None else value}")


cfg = load_config(config_path)

robot = getattr(cfg, "robot", None)
dataset = getattr(cfg, "dataset", None)
inference = getattr(cfg, "inference", None)
mqtt = getattr(cfg, "mqtt", None)
mirror = getattr(cfg, "collection_robot", None)
action = getattr(cfg, "collection_teleop", None)

if getattr(cfg, "teleop", None) is None:
    emit("PASS", "legacy teleop section is absent")
else:
    emit("FAIL", "legacy teleop section must be null or absent in teleop collection mode")

if mirror is None or action is None:
    emit("FAIL", "collection_robot and collection_teleop must both be configured")
else:
    emit("PASS", "collection_robot and collection_teleop are configured")

if mirror is not None and action is not None:
    if (
        str(getattr(mirror, "type", "")) == "litearm_teleop_mirror"
        and str(getattr(action, "type", "")) == "litearm_teleop_action"
    ):
        emit("PASS", "collection devices: litearm_teleop_mirror + litearm_teleop_action")
    else:
        emit(
            "FAIL",
            "unexpected collection device types: "
            f"{getattr(mirror, 'type', None)} + {getattr(action, 'type', None)}",
        )

    if getattr(dataset, "action_source", None) == "current_action":
        emit("PASS", "dataset.action_source=current_action")
    else:
        emit("FAIL", "dataset.action_source must be current_action")

    if getattr(robot, "enable_on_startup", True) is False:
        emit("PASS", "robot.enable_on_startup=false")
    else:
        emit("FAIL", "robot.enable_on_startup must be false; the upstream teleop owns the follower")

    if getattr(robot, "zero_gravity_on_collection", True) is False:
        emit("PASS", "robot.zero_gravity_on_collection=false")
    else:
        emit("FAIL", "robot.zero_gravity_on_collection must be false in teleop collection mode")

    if getattr(inference, "allow_remote_motion", True) is False:
        emit("PASS", "inference.allow_remote_motion=false")
    else:
        emit("FAIL", "inference.allow_remote_motion must be false for a collection-only deployment")

    cameras = getattr(mirror, "cameras", None) or {}
    names = sorted(cameras)
    if names == ["front", "wrist"]:
        emit("PASS", "collection cameras: front + wrist")
    else:
        emit("FAIL", "collection cameras must be exactly front and wrist, got: " + (", ".join(names) or "none"))

    selectors = []
    for name in ("wrist", "front"):
        camera = cameras.get(name)
        if camera is None:
            emit("FAIL", f"collection camera missing: {name}")
            meta(f"CAMERA_{name.upper()}", "")
            continue
        selector = getattr(camera, "index_or_path", None)
        meta(f"CAMERA_{name.upper()}", selector)
        text = "" if selector is None else str(selector)
        if not text or text in ("auto", "camera_match"):
            emit("FAIL", f"collection camera {name} must use an explicit by-id selector")
        else:
            selectors.append(text)
        width = getattr(camera, "width", None)
        height = getattr(camera, "height", None)
        fps = getattr(camera, "fps", None)
        if (width, height, fps) != (640, 480, 30):
            emit("WARN", f"collection camera {name} is {width}x{height}@{fps}; the contract expects 640x480@30")
    if len(selectors) == 2 and len(set(selectors)) == 2:
        emit("PASS", "collection camera selectors are distinct")
    elif selectors:
        emit("FAIL", "collection camera selectors must be distinct")

    source_fields = [
        "reference_root",
        "reference_commit",
        "record_host",
        "record_port",
        "arm_id",
        "session_id",
        "topic_prefix",
        "record_protocol",
        "require_gripper",
        "max_master_age_ms",
        "max_tick_age_ms",
        "max_grip_age_ms",
        "assume_same_clock",
        "stale_s",
        "first_frame_timeout_s",
        "gripper_action_mode",
    ]
    mirror_source = {name: str(getattr(mirror, name, None)) for name in source_fields}
    action_source = {name: str(getattr(action, name, None)) for name in source_fields}
    differing = [name for name in source_fields if mirror_source[name] != action_source[name]]
    if differing:
        emit("FAIL", "record source fields differ: " + ", ".join(differing))
    else:
        emit("PASS", "record source fields match across both sections")

    reference_commit = str(getattr(mirror, "reference_commit", ""))
    if reference_commit == expected_reference:
        emit("PASS", f"configured reference_commit: {reference_commit}")
    else:
        emit("FAIL", f"reference_commit must be {expected_reference}, got {reference_commit or 'empty'}")

    reference_root = getattr(mirror, "reference_root", None)
    meta("REFERENCE_ROOT", reference_root)
    if reference_root is None or not Path(str(reference_root)).is_absolute():
        emit("FAIL", "collection_robot.reference_root must be an absolute path")

    record_host = str(getattr(mirror, "record_host", ""))
    record_port = getattr(mirror, "record_port", None)
    meta("RECORD_PORT", record_port)
    if record_host in ("127.0.0.1", "localhost", "::1"):
        emit("PASS", f"record bridge host: {record_host}")
    else:
        emit("WARN", f"record bridge host is {record_host}; the bridge usually listens on loopback")
    if record_port == 17449:
        emit("PASS", "record bridge port: 17449")
    else:
        emit("WARN", f"record bridge port is {record_port}; the documented default is 17449")

    protocol = str(getattr(mirror, "record_protocol", ""))
    if protocol == "gui_bridge":
        emit("PASS", "record protocol: gui_bridge")
    else:
        emit("FAIL", f"record_protocol must be gui_bridge, got {protocol or 'empty'}")
    if getattr(mirror, "assume_same_clock", False):
        emit("PASS", "assume_same_clock=true")
    else:
        emit("FAIL", "assume_same_clock must be true for the bridge timestamps")

    if bool(getattr(mirror, "require_gripper", False)):
        emit("PASS", "require_gripper=true (8-D contract)")
    else:
        emit("WARN", "require_gripper=false records 7-D data; the current acceptance target is 8-D")

    if bool(getattr(robot, "gripper_present", False)) != bool(
        getattr(mirror, "require_gripper", False)
    ):
        emit("WARN", "robot.gripper_present and collection require_gripper differ")

if dataset is not None:
    root = getattr(dataset, "root", None)
    meta("DATASET_ROOT", root)
    if root is None or not Path(str(root)).is_absolute():
        emit("FAIL", "dataset.root must be an absolute path")
    if getattr(dataset, "video", False) is True:
        emit("PASS", "dataset.video=true")
    else:
        emit("FAIL", "dataset.video must be true for the v2.1 video contract")
    codec = str(getattr(dataset, "vcodec", ""))
    if codec == "h264":
        emit("PASS", "dataset.vcodec=h264")
    else:
        emit("FAIL", f"dataset.vcodec must be h264, got {codec or 'empty'}")

if robot is not None:
    meta("ROBOT_PORT", getattr(robot, "port", None))
    robot_id = str(getattr(robot, "id", ""))
    if robot_id and "REPLACE_WITH" not in robot_id:
        emit("PASS", f"robot.id: {robot_id}")
    else:
        emit("FAIL", "robot.id is missing or still a placeholder")
    calibration = getattr(robot, "gripper_calibration_path", None)
    mount = getattr(robot, "gripper_mount", None)
    meta("GRIPPER_CALIBRATION", calibration)
    if bool(calibration) != bool(mount):
        emit("PASS", "exactly one gripper calibration source is configured")
    else:
        emit("FAIL", "configure exactly one of robot.gripper_calibration_path and robot.gripper_mount")

if mqtt is not None and robot is not None:
    if str(getattr(mqtt, "robot_id", "")) == str(getattr(robot, "id", "")):
        emit("PASS", "mqtt.robot_id matches robot.id")
    else:
        emit("FAIL", "mqtt.robot_id must equal robot.id")

streams = getattr(cfg, "video_streams", None) or {}
if len(streams) >= 2:
    emit("PASS", f"video stream panes configured: {len(streams)}")
else:
    emit("WARN", "expected two video_streams entries (left_wrist_camera and head_camera)")
PY
  then
    decode_ok=0
  fi
  if ((decode_ok == 0)); then
    fail "configuration decode failed with the 0.5.0 schema"
    sed -n '1,6p' "$DECODE_ERR" 2>/dev/null | while IFS= read -r line; do
      info "$line"
    done
  else
    pass "configuration decodes with the 0.5.0 schema"
    while IFS=$'\t' read -r kind first second; do
      case "$kind" in
        PASS) pass "$first" ;;
        WARN) warn "$first" ;;
        FAIL) fail "$first" ;;
        META) printf -v "META_$first" '%s' "$second" ;;
      esac
    done <"$DECODE_OUT"
  fi
fi

# ---- pinned reference ------------------------------------------------------

section "Pinned record layer"
if [[ -n "$REFERENCE_ROOT" ]]; then
  if [[ -n "${META_REFERENCE_ROOT:-}" && "$REFERENCE_ROOT" != "$META_REFERENCE_ROOT" ]]; then
    warn "CLI reference root overrides the configured path: $META_REFERENCE_ROOT -> $REFERENCE_ROOT"
  fi
elif [[ -n "${META_REFERENCE_ROOT:-}" ]]; then
  REFERENCE_ROOT="$META_REFERENCE_ROOT"
else
  REFERENCE_ROOT="$DEFAULT_REFERENCE_ROOT"
fi
if [[ ! -d "$REFERENCE_ROOT" ]]; then
  fail "reference checkout not found: $REFERENCE_ROOT"
else
  pass "reference checkout: $REFERENCE_ROOT"
  source_file="$REFERENCE_ROOT/src/lerobot_robot_litearm/_hardware/record/source.py"
  if [[ -f "$source_file" ]]; then
    pass "record layer source present"
  else
    fail "record layer source missing: $source_file"
  fi
  reference_commit=""
  if [[ -f "$REFERENCE_ROOT/REFERENCE_COMMIT" ]]; then
    reference_commit=$(tr -d '[:space:]' <"$REFERENCE_ROOT/REFERENCE_COMMIT")
  elif [[ -d "$REFERENCE_ROOT/.git" ]] && command -v git >/dev/null 2>&1; then
    reference_commit=$(git -C "$REFERENCE_ROOT" rev-parse HEAD 2>/dev/null || true)
  fi
  if [[ -z "$reference_commit" ]]; then
    fail "cannot determine the reference commit; keep .git or add REFERENCE_COMMIT"
  elif [[ "$reference_commit" == "$EXPECTED_REFERENCE_COMMIT" ]]; then
    pass "reference commit: $reference_commit"
  else
    fail "reference commit mismatch: expected $EXPECTED_REFERENCE_COMMIT, got $reference_commit"
  fi
fi

# ---- hardware placeholders -------------------------------------------------

section "Hardware readiness (warnings expected before the robot is attached)"
robot_port="${META_ROBOT_PORT:-}"
if [[ -z "$robot_port" ]]; then
  warn "robot.port is unset; the client will auto-select an STM32 CDC device"
elif [[ "$robot_port" == *REPLACE_WITH* ]]; then
  warn "robot.port still contains a placeholder: $robot_port"
elif [[ -e "$robot_port" ]]; then
  pass "follower CDC device: $robot_port"
else
  warn "follower CDC device not present: $robot_port (expected before hardware)"
fi

if compgen -G '/dev/ttyACM*' >/dev/null; then
  pass "USB CDC devices present: $(compgen -G '/dev/ttyACM*' | tr '\n' ' ')"
else
  warn "no /dev/ttyACM* device; expected before the arms are connected"
fi

for camera_name in WRIST FRONT; do
  camera_path="META_CAMERA_${camera_name}"
  camera_path="${!camera_path:-}"
  if [[ -z "$camera_path" || "$camera_path" == "None" ]]; then
    warn "camera selector is unset: $camera_name"
  elif [[ "$camera_path" == *REPLACE_WITH* ]]; then
    warn "camera selector still contains a placeholder: $camera_path"
  elif [[ -e "$camera_path" ]]; then
    pass "camera selector resolves: $camera_name -> $camera_path"
  else
    warn "camera selector does not resolve: $camera_name -> $camera_path (expected before hardware)"
  fi
done

if command -v ip >/dev/null 2>&1; then
  can_links=$(ip -br link show type can 2>/dev/null || true)
  if [[ -n "$can_links" ]]; then
    pass "CAN interfaces present: $(printf '%s\n' "$can_links" | awk '{print $1}' | tr '\n' ' ')"
    while read -r name state _; do
      [[ -z "$name" ]] && continue
      [[ "$state" == "UP" ]] || warn "CAN interface $name is not UP"
    done <<<"$can_links"
  else
    warn "no SocketCAN interface; bring can0/can1 up before the upstream teleop"
  fi
else
  warn "ip command missing; cannot inspect CAN interfaces"
fi

gripper_calibration="${META_GRIPPER_CALIBRATION:-}"
if [[ -n "$gripper_calibration" && "$gripper_calibration" != "None" ]]; then
  if [[ "$gripper_calibration" == *REPLACE_WITH* ]]; then
    warn "gripper calibration path still contains a placeholder: $gripper_calibration"
  elif [[ -f "$gripper_calibration" ]]; then
    pass "gripper calibration file: $gripper_calibration"
  else
    warn "gripper calibration file missing: $gripper_calibration (copy the measured file before hardware)"
  fi
fi

# ---- ports and data --------------------------------------------------------

section "Ports and data"
record_port="${META_RECORD_PORT:-17449}"
if command -v ss >/dev/null 2>&1; then
  if ss -ltn 2>/dev/null | awk 'NR > 1 {print $4}' | grep -Eq "[:.]${record_port}$"; then
    pass "record bridge port ${record_port} is listening"
  else
    warn "record bridge port ${record_port} is not listening; start the upstream bridge before teleop.connect"
  fi
  for video_port in 8443 8444; do
    if ss -ltn 2>/dev/null | awk 'NR > 1 {print $4}' | grep -Eq "[:.]${video_port}$"; then
      warn "video port ${video_port} is already in use; stop the previous client or change video_stream.port"
    else
      pass "video port ${video_port} is free"
    fi
  done
else
  warn "ss command missing; cannot inspect listening ports"
fi

dataset_root="${META_DATASET_ROOT:-/var/lib/litearm/datasets}"
if [[ -d "$dataset_root" ]]; then
  if ((EUID == 0)) && id litearm >/dev/null 2>&1; then
    if runuser -u litearm -- test -w "$dataset_root" 2>/dev/null; then
      pass "dataset root is writable by litearm: $dataset_root"
    else
      fail "dataset root is not writable by litearm: $dataset_root"
    fi
  else
    pass "dataset root exists: $dataset_root"
  fi
  available_kb=$(df -Pk "$dataset_root" 2>/dev/null | awk 'NR == 2 {print $4}')
  if [[ -n "$available_kb" ]]; then
    available_gib=$((available_kb / 1024 / 1024))
    if ((available_gib < 5)); then
      fail "dataset filesystem has only ${available_gib} GiB free; free space before recording"
    elif ((available_gib < 20)); then
      warn "dataset filesystem has ${available_gib} GiB free; recordings and videos need headroom"
    else
      pass "dataset filesystem free space: ${available_gib} GiB"
    fi
  fi
else
  warn "dataset root does not exist yet: $dataset_root (the client creates task directories on first use)"
fi

# ---- packages --------------------------------------------------------------

section "Host packages"
ffmpeg_path=$(command -v ffmpeg 2>/dev/null || true)
if [[ -n "$ffmpeg_path" ]]; then
  case "$ffmpeg_path" in
    /usr/bin/ffmpeg | /usr/local/bin/ffmpeg | /opt/*/ffmpeg | /opt/*/bin/ffmpeg)
      if "$ffmpeg_path" -version >/dev/null 2>&1; then
        pass "ffmpeg: $ffmpeg_path"
      else
        fail "ffmpeg is not runnable: $ffmpeg_path"
      fi
      ;;
    *)
      warn "ffmpeg is only available at $ffmpeg_path; the litearm service may not see it (install the system package)"
      ;;
  esac
else
  fail "ffmpeg not found; install it with 'sudo apt-get install -y ffmpeg'"
fi
for command_name in curl ip ss; do
  if command -v "$command_name" >/dev/null 2>&1; then
    pass "command available: $command_name"
  else
    warn "command missing: $command_name"
  fi
done
if command -v git >/dev/null 2>&1; then
  pass "command available: git (needed to stage the pinned reference)"
else
  warn "git missing; stage the pinned reference on another host or add a REFERENCE_COMMIT marker"
fi
if dpkg-query -W -f='${Status}' libgl1 2>/dev/null | grep -q 'install ok installed'; then
  pass "package installed: libgl1"
else
  warn "package missing: libgl1"
fi
if dpkg-query -W -f='${Status}' libglib2.0-0t64 2>/dev/null | grep -q 'install ok installed' \
  || dpkg-query -W -f='${Status}' libglib2.0-0 2>/dev/null | grep -q 'install ok installed'; then
  pass "package installed: GLib runtime"
else
  warn "package missing: libglib2.0-0t64 or libglib2.0-0"
fi
if dpkg-query -W -f='${Status}' can-utils 2>/dev/null | grep -q 'install ok installed'; then
  pass "package installed: can-utils"
else
  warn "package missing: can-utils (needed to bring up gripper CAN buses)"
fi

# ---- service ---------------------------------------------------------------

section "Service"
if command -v systemctl >/dev/null 2>&1; then
  if systemctl list-unit-files "$SERVICE.service" >/dev/null 2>&1; then
    state=$(systemctl is-active "$SERVICE" 2>/dev/null || true)
    case "$state" in
      active)
        pass "service is active: $SERVICE"
        restarts=$(systemctl show -p NRestarts --value "$SERVICE" 2>/dev/null || true)
        if [[ "$restarts" =~ ^[0-9]+$ ]] && ((restarts > 0)); then
          warn "service has restarted ${restarts} time(s); check 'litearm logs' for a crash loop"
        fi
        ;;
      activating | deactivating | reloading)
        warn "service is $state; a crash-restart loop usually means the configuration is invalid (run 'litearm logs')"
        ;;
      failed)
        warn "service is failed; run 'litearm logs' after installing the final configuration"
        ;;
      inactive)
        pass "service is inactive (expected before the configuration and hardware are ready)"
        ;;
      *)
        warn "service state is unknown: ${state:-empty}"
        ;;
    esac
  else
    warn "systemd unit not installed: $SERVICE (run install.sh)"
  fi
else
  warn "systemctl missing; cannot inspect the service"
fi

# ---- summary ---------------------------------------------------------------

printf '\n== Summary ==\n'
printf 'FAIL: %d   WARN: %d\n' "$FAILS" "$WARNS"
printf 'Record bridge expected on 127.0.0.1:%s; upstream teleop commit %s\n' "${META_RECORD_PORT:-17449}" "$EXPECTED_TELEOP_COMMIT"
if ((FAILS > 0)); then
  printf 'result: FAIL - fix the FAIL items before connecting hardware\n'
  exit 1
fi
if ((STRICT == 1 && WARNS > 0)); then
  printf 'result: WARN (strict) - fix the warnings before hardware day\n'
  exit 1
fi
printf 'result: PASS with warnings - warnings are expected until the robot is attached\n'
exit 0
