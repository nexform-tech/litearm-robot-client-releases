#!/usr/bin/env bash
# Stage the pinned lerobot_robot_litearm reference checkout used by the
# isomorphic teleop record layer. The client reads this tree without importing
# it into its own virtualenv.
#
# The source checkout is never modified. The pinned commit is exported with
# `git archive`; a REFERENCE_COMMIT marker is written so the client can verify
# the revision after the .git directory is gone.
set -euo pipefail

EXPECTED_COMMIT="316355cc17ad9a7dc6084a6ce4fff18989d26866"
REQUIRED_PATH="src/lerobot_robot_litearm/_hardware/record/source.py"
DEST="/opt/litearm/reference/lerobot_robot_litearm"
SOURCE=""
FORCE=0
DRY_RUN=0
ARCHIVE=""
STAGE=""

usage() {
  cat <<'EOF'
Usage: stage-teleop-reference.sh --source DIR [options]

Export the pinned lerobot_robot_litearm revision for the teleop record layer.

  --source DIR   Existing git checkout of lerobot_robot_litearm that contains
                 the pinned commit. The working tree is not modified.
  --dest DIR     Destination tree (default:
                 /opt/litearm/reference/lerobot_robot_litearm)
  --force        Back up a non-empty destination, then replace it
  --dry-run      Print what would happen without writing anything
  -h, --help     Show this help

Run with sudo when writing the default destination under /opt.
EOF
}

die() {
  printf 'stage-teleop-reference: %s\n' "$*" >&2
  exit 1
}

note() {
  printf '%s\n' "$*"
}

cleanup() {
  if [[ -n "$ARCHIVE" && -f "$ARCHIVE" ]]; then
    rm -f "$ARCHIVE"
  fi
  if [[ -n "$STAGE" && -d "$STAGE" ]]; then
    rm -rf "$STAGE"
  fi
  return 0
}
trap cleanup EXIT

while (($#)); do
  case "$1" in
    --source)
      [[ $# -ge 2 ]] || die "--source requires a directory"
      SOURCE="$2"
      shift 2
      ;;
    --source=*)
      SOURCE="${1#*=}"
      shift
      ;;
    --dest)
      [[ $# -ge 2 ]] || die "--dest requires a directory"
      DEST="$2"
      shift 2
      ;;
    --dest=*)
      DEST="${1#*=}"
      shift
      ;;
    --force)
      FORCE=1
      shift
      ;;
    --dry-run)
      DRY_RUN=1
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

[[ -n "$SOURCE" ]] || die "--source is required; point it at a lerobot_robot_litearm checkout"
[[ -d "$SOURCE" ]] || die "source directory not found: $SOURCE"
SOURCE=$(readlink -f "$SOURCE")
git -C "$SOURCE" rev-parse --is-inside-work-tree >/dev/null 2>&1 \
  || die "source is not a git checkout: $SOURCE"
git -C "$SOURCE" cat-file -e "${EXPECTED_COMMIT}^{commit}" 2>/dev/null \
  || die "pinned commit $EXPECTED_COMMIT is not present in $SOURCE; fetch it first (for example: git -C \"$SOURCE\" fetch origin $EXPECTED_COMMIT)"

actual=$(git -C "$SOURCE" rev-parse HEAD)
note "source: $SOURCE"
note "source HEAD: $actual"
if [[ "$actual" != "$EXPECTED_COMMIT" ]]; then
  note "source HEAD differs from the pinned commit; exporting $EXPECTED_COMMIT from the object database"
fi

ARCHIVE=$(mktemp)
git -C "$SOURCE" archive --format=tar "$EXPECTED_COMMIT" >"$ARCHIVE"
if ! tar -tf "$ARCHIVE" | grep -qx "$REQUIRED_PATH"; then
  rm -f "$ARCHIVE"
  die "pinned commit does not contain $REQUIRED_PATH"
fi

if [[ -e "$DEST" && -n "$(find "$DEST" -mindepth 1 -maxdepth 1 -print -quit 2>/dev/null)" && "$FORCE" -ne 1 ]]; then
  rm -f "$ARCHIVE"
  die "destination is not empty: $DEST (use --force to back it up and replace it)"
fi

if ((DRY_RUN)); then
  note "would export $EXPECTED_COMMIT to $DEST"
  note "would write $DEST/REFERENCE_COMMIT"
  rm -f "$ARCHIVE"
  exit 0
fi

destination_parent=$(dirname "$DEST")
mkdir -p "$destination_parent"
STAGE=$(mktemp -d "$destination_parent/.stage-ref-XXXXXX")
tar -xf "$ARCHIVE" -C "$STAGE"
printf '%s\n' "$EXPECTED_COMMIT" >"$STAGE/REFERENCE_COMMIT"
chmod -R a+rX "$STAGE"
if ((EUID == 0)); then
  chown -R root:root "$STAGE"
fi
rm -f "$ARCHIVE"
ARCHIVE=""

if [[ -e "$DEST" ]]; then
  backup="$DEST.bak.$(date +%Y%m%d%H%M%S)"
  mv "$DEST" "$backup"
  note "backed up previous destination to $backup"
fi
mv "$STAGE" "$DEST"
STAGE=""
if ((EUID == 0)); then
  chown root:root "$DEST"
fi

note "staged: $DEST"
note "REFERENCE_COMMIT: $(cat "$DEST/REFERENCE_COMMIT")"
note "record layer: $DEST/$REQUIRED_PATH"
note "verify with: sudo ./scripts/preflight-teleop-host.sh"
