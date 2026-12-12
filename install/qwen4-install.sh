#!/usr/bin/env bash

# Copyright (c) 2021-2026 community-scripts ORG
# Author: Philipp
# License: MIT | https://github.com/community-scripts/ProxmoxVE/raw/main/LICENSE
# Source: https://huggingface.co/omko-ai/Qwen4-35B-A3B-llama_cpp-GGUF

source /dev/stdin <<<"$FUNCTIONS_FILE_PATH"
color
verb_ip6
catch_errors
setting_up_container
network_check
update_os

HF_REPO="omko-ai/Qwen4-35B-A3B-llama_cpp-GGUF"
MODEL_FILE="Qwen4-35B-A3B-llama_cpp-IQ2_XS-24.5GB.gguf"
MMPROJ_FILE="mmproj-Qwen4-35B-A3B-llama_cpp-F16-0.9GB.gguf"

msg_info "Installing Dependencies"
$STD apt install -y \
  curl \
  wget \
  ca-certificates \
  libgomp1 \
  libcurl4t64 \
  libvulkan1 \
  mesa-vulkan-drivers \
  vulkan-tools
msg_ok "Installed Dependencies"

LLAMA_TAG="$(curl -fsSL "https://api.github.com/repos/ggml-org/llama.cpp/releases?per_page=30" | grep -oE '"tag_name": *"b[0-9]+"' | head -n1 | grep -oE 'b[0-9]+')"
if [[ -z "$LLAMA_TAG" ]]; then
  msg_error "Could not determine the latest llama.cpp build tag"
  exit 1
fi
fetch_and_deploy_gh_release "llama-cpp" "ggml-org/llama.cpp" "prebuild" "$LLAMA_TAG" "/opt/llama.cpp" "llama-${LLAMA_TAG}-bin-ubuntu-vulkan-x64.tar.gz"

msg_info "Checking Vulkan"
if vulkaninfo --summary 2>/dev/null | grep -qi "deviceName"; then
  msg_ok "Vulkan device found: $(vulkaninfo --summary 2>/dev/null | grep -i deviceName | head -n1 | sed 's/^[ \t]*//')"
else
  msg_warn "No Vulkan device found - check /dev/dri passthrough and host kernel/Mesa. llama.cpp will fall back to CPU."
fi

msg_info "Downloading Model (${MODEL_FILE}, ~24.5 GB - this takes a while)"
mkdir -p /opt/qwen4/models
$STD wget -c -q -O "/opt/qwen4/models/${MODEL_FILE}" "https://huggingface.co/${HF_REPO}/resolve/main/${MODEL_FILE}"
$STD wget -c -q -O "/opt/qwen4/models/${MMPROJ_FILE}" "https://huggingface.co/${HF_REPO}/resolve/main/${MMPROJ_FILE}"
msg_ok "Downloaded Model"

msg_info "Creating Service"
cat <<EOF >/opt/qwen4/qwen4.env
MODEL=/opt/qwen4/models/${MODEL_FILE}
MMPROJ=/opt/qwen4/models/${MMPROJ_FILE}
CTX=65536
CACHE_TYPE=q8_0
HOST=0.0.0.0
PORT=8080
# Extra llama-server flags, e.g. "--no-mmproj" to save ~1 GB, or remove --spec-type if MTP fails on Vulkan
EXTRA_ARGS="--spec-type draft-mtp"
EOF

cat <<'EOF' >/opt/qwen4/run.sh
#!/usr/bin/env bash
source /opt/qwen4/qwen4.env
BIN="$(find /opt/llama.cpp -name llama-server -type f | head -n1)"
export LD_LIBRARY_PATH="$(dirname "$BIN"):${LD_LIBRARY_PATH:-}"
exec "$BIN" \
  -m "$MODEL" --mmproj "$MMPROJ" \
  -ngl 99 -c "$CTX" -np 1 -fa on \
  -ctk "$CACHE_TYPE" -ctv "$CACHE_TYPE" \
  --jinja \
  --temp 1.0 --top-p 0.95 --top-k 20 --min-p 0 \
  --host "$HOST" --port "$PORT" \
  $EXTRA_ARGS
EOF
chmod +x /opt/qwen4/run.sh

cat <<EOF >/etc/systemd/system/qwen4.service
[Unit]
Description=Qwen4-35B-A3B (llama.cpp server)
After=network.target

[Service]
Type=simple
ExecStart=/opt/qwen4/run.sh
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF
systemctl enable -q --now qwen4
msg_ok "Created Service"

motd_ssh
customize
cleanup_lxc
