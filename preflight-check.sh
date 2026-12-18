#!/usr/bin/env bash
# preflight-check.sh: check that this machine is ready to run local models for a small private AI server.
# by Minda Shewangizaw (private-ai-server-starter)
#
# Checks the NVIDIA driver and GPU memory, Docker and the NVIDIA Container
# Toolkit, disk space, RAM, and whether the ports the stack wants are free.
# Prints a PASS/WARN/FAIL table.
#
# Exit codes: 0 = all good, 1 = warnings only, 2 = at least one failure,
#             3 = usage error

set -euo pipefail

VERSION="1.0"
MIN_DISK_GB=100
MIN_VRAM_GB=8
MIN_RAM_GB=16
DOCKER_TEST_IMAGE="nvidia/cuda:12.6.3-base-ubuntu22.04"
SKIP_GPU_TEST=0
PORTS=()

usage() {
  cat <<USAGE
Usage: $(basename "$0") [options]

Options:
  --min-disk-gb N     Minimum free disk space in GB (default: $MIN_DISK_GB)
  --min-vram-gb N     Minimum memory per GPU in GB (default: $MIN_VRAM_GB)
  --min-ram-gb N      Minimum system RAM in GB (default: $MIN_RAM_GB)
  --port N            Port that must be free (repeatable; default: 3000, the Open WebUI port)
  --skip-gpu-test     Don't run the container GPU test (it pulls a small CUDA image)
  -h, --help          Show this help
  --version           Show version

Exit codes: 0 = PASS, 1 = WARN, 2 = FAIL, 3 = usage error
USAGE
}

is_number() { [[ "$1" =~ ^[0-9]+$ ]]; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --min-disk-gb)
      if [[ $# -lt 2 ]] || ! is_number "$2"; then echo "error: --min-disk-gb needs a number" >&2; exit 3; fi
      MIN_DISK_GB="$2"; shift 2 ;;
    --min-vram-gb)
      if [[ $# -lt 2 ]] || ! is_number "$2"; then echo "error: --min-vram-gb needs a number" >&2; exit 3; fi
      MIN_VRAM_GB="$2"; shift 2 ;;
    --min-ram-gb)
      if [[ $# -lt 2 ]] || ! is_number "$2"; then echo "error: --min-ram-gb needs a number" >&2; exit 3; fi
      MIN_RAM_GB="$2"; shift 2 ;;
    --port)
      if [[ $# -lt 2 ]] || ! is_number "$2"; then echo "error: --port needs a number" >&2; exit 3; fi
      PORTS+=("$2"); shift 2 ;;
    --skip-gpu-test) SKIP_GPU_TEST=1; shift ;;
    -h|--help) usage; exit 0 ;;
    --version) echo "preflight-check.sh $VERSION"; exit 0 ;;
    *) echo "error: unknown option: $1" >&2; usage >&2; exit 3 ;;
  esac
done
[[ ${#PORTS[@]} -eq 0 ]] && PORTS=(3000)

FAILS=0
WARNS=0
ROWS=()

add() {
  # add STATUS CHECK DETAIL
  local status="$1"
  ROWS+=("$status|$2|$3")
  case "$status" in
    FAIL) FAILS=$((FAILS + 1)) ;;
    WARN) WARNS=$((WARNS + 1)) ;;
  esac
}

have() { command -v "$1" >/dev/null 2>&1; }

# Docker may need sudo for this user
DOCKER=(docker)
docker_ok=0
if have docker; then
  if docker info >/dev/null 2>&1; then
    docker_ok=1
  elif have sudo && sudo -n docker info >/dev/null 2>&1; then
    DOCKER=(sudo docker)
    docker_ok=1
  fi
fi

echo "Private AI server preflight check $VERSION on $(hostname), $(date '+%Y-%m-%d %H:%M %Z')"
echo

# --- OS ---------------------------------------------------------------------
if [[ -r /etc/os-release ]]; then
  # shellcheck disable=SC1091
  . /etc/os-release
  add PASS "operating system" "${PRETTY_NAME:-unknown} ($(uname -m))"
else
  add WARN "operating system" "cannot read /etc/os-release ($(uname -s) $(uname -m))"
fi

# --- NVIDIA driver and GPUs -------------------------------------------------
if have nvidia-smi && nvidia-smi >/dev/null 2>&1; then
  driver="$(nvidia-smi --query-gpu=driver_version --format=csv,noheader | head -n1 | tr -d ' ')"
  add PASS "nvidia driver" "driver $driver"
  mapfile -t gpu_lines < <(nvidia-smi --query-gpu=index,name,memory.total --format=csv,noheader,nounits)
  add PASS "gpu count" "${#gpu_lines[@]} GPU(s) visible"
  total_vram=0
  for line in "${gpu_lines[@]}"; do
    IFS=',' read -r idx name mem <<<"$line"
    idx="$(echo "$idx" | tr -d ' ')"; name="$(echo "$name" | sed 's/^ *//;s/ *$//')"; mem="$(echo "$mem" | tr -d ' ')"
    vram_gb=$((mem / 1024))
    total_vram=$((total_vram + mem))
    if (( vram_gb < MIN_VRAM_GB )); then
      add WARN "gpu $idx memory" "$name: ${vram_gb} GB, below ${MIN_VRAM_GB} GB (small models only)"
    else
      add PASS "gpu $idx memory" "$name: ${vram_gb} GB"
    fi
  done
  if (( ${#gpu_lines[@]} > 1 )); then
    add PASS "total gpu memory" "$((total_vram / 1024)) GB across ${#gpu_lines[@]} GPUs"
  fi
else
  add FAIL "nvidia driver" "nvidia-smi not found or not working. Install the NVIDIA driver first."
fi

# --- Docker -----------------------------------------------------------------
if ! have docker; then
  add FAIL "docker" "docker not found. Install Docker Engine and the Compose plugin."
elif (( docker_ok == 0 )); then
  add FAIL "docker" "docker is installed but the daemon isn't reachable (is it running? does this user need the docker group or sudo?)"
else
  dver="$("${DOCKER[@]}" version --format '{{.Server.Version}}' 2>/dev/null || echo unknown)"
  add PASS "docker" "Docker Engine $dver running"
  if cver="$("${DOCKER[@]}" compose version --short 2>/dev/null)"; then
    add PASS "docker compose" "Compose plugin $cver"
  else
    add FAIL "docker compose" "Compose plugin not found. Install docker-compose-plugin."
  fi
fi

# --- NVIDIA Container Toolkit ----------------------------------------------
if have nvidia-ctk; then
  add PASS "nvidia container toolkit" "nvidia-ctk $(nvidia-ctk --version 2>/dev/null | awk '/version/ {print $NF; exit}')"
else
  add WARN "nvidia container toolkit" "nvidia-ctk not found in PATH. The container GPU test below is the real check."
fi

if (( docker_ok == 1 )) && have nvidia-smi; then
  if (( SKIP_GPU_TEST == 1 )); then
    add INFO "container gpu test" "skipped (--skip-gpu-test)"
  elif "${DOCKER[@]}" run --rm --gpus all "$DOCKER_TEST_IMAGE" nvidia-smi -L >/dev/null 2>&1; then
    add PASS "container gpu test" "a container can see the GPU(s)"
  else
    add FAIL "container gpu test" "a container could not see the GPUs. Install/configure the NVIDIA Container Toolkit: sudo nvidia-ctk runtime configure --runtime=docker && sudo systemctl restart docker"
  fi
fi

# --- Disk -------------------------------------------------------------------
docker_root="/var/lib/docker"
if (( docker_ok == 1 )); then
  root_dir="$("${DOCKER[@]}" info --format '{{.DockerRootDir}}' 2>/dev/null || true)"
  [[ -n "$root_dir" && -d "$root_dir" ]] && docker_root="$root_dir"
fi
check_path="$docker_root"
[[ -d "$check_path" ]] || check_path="/"
free_gb="$(df -BG --output=avail "$check_path" | tail -n1 | tr -dc '0-9')"
if (( free_gb < MIN_DISK_GB / 2 )); then
  add FAIL "disk space" "${free_gb} GB free on $check_path, need at least $MIN_DISK_GB GB"
elif (( free_gb < MIN_DISK_GB )); then
  add WARN "disk space" "${free_gb} GB free on $check_path, ${MIN_DISK_GB} GB recommended for models and backups"
else
  add PASS "disk space" "${free_gb} GB free on $check_path"
fi
if have lsblk && lsblk -d -o NAME,ROTA 2>/dev/null | awk 'NR>1 && $1 !~ /^(loop|sr)/ && $2 == 0 {found=1} END {exit !found}'; then
  add PASS "storage type" "at least one non-rotational disk (SSD/NVMe) found"
else
  add WARN "storage type" "no SSD/NVMe detected. Model loading is much slower from spinning disks."
fi

# --- RAM --------------------------------------------------------------------
if [[ -r /proc/meminfo ]]; then
  ram_gb=$(( $(awk '/MemTotal/ {print $2}' /proc/meminfo) / 1024 / 1024 ))
  if (( ram_gb < MIN_RAM_GB )); then
    add WARN "system ram" "${ram_gb} GB, ${MIN_RAM_GB} GB or more recommended"
  else
    add PASS "system ram" "${ram_gb} GB"
  fi
fi

# --- Ports ------------------------------------------------------------------
port_in_use() {
  local port="$1"
  if have ss; then
    ss -Hltn 2>/dev/null | awk -v p=":$port" '$4 ~ p"$" {found=1} END {exit !found}'
  elif have netstat; then
    netstat -ltn 2>/dev/null | awk -v p=":$port" '$4 ~ p"$" {found=1} END {exit !found}'
  else
    return 2
  fi
}
for port in "${PORTS[@]}"; do
  set +e
  port_in_use "$port"
  rc=$?
  set -e
  case "$rc" in
    0) add WARN "port $port" "already in use. Stop that service or change HTTPS_PORT/HTTP_PORT in .env" ;;
    1) add PASS "port $port" "free" ;;
    *) add INFO "port $port" "can't check (ss and netstat missing)" ;;
  esac
done

# --- Tools the scripts use --------------------------------------------------
for tool in curl tar openssl; do
  if have "$tool"; then
    add PASS "tool $tool" "installed"
  else
    add WARN "tool $tool" "missing. Install it with your package manager."
  fi
done

# --- Output -----------------------------------------------------------------
printf '%-6s  %-26s  %s\n' "STATUS" "CHECK" "DETAIL"
printf '%-6s  %-26s  %s\n' "------" "--------------------------" "------"
for row in "${ROWS[@]}"; do
  IFS='|' read -r st chk detail <<<"$row"
  printf '%-6s  %-26s  %s\n' "$st" "$chk" "$detail"
done
echo

if (( FAILS > 0 )); then
  echo "Result: FAIL ($FAILS fail, $WARNS warn)"
  exit 2
elif (( WARNS > 0 )); then
  echo "Result: WARN (0 fail, $WARNS warn)"
  exit 1
else
  echo "Result: PASS (0 fail, 0 warn)"
  exit 0
fi
