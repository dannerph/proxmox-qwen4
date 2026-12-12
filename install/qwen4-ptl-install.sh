#!/usr/bin/env bash

# Copyright (c) 2021-2026 community-scripts ORG
# Author: Philipp
# License: MIT | https://github.com/community-scripts/ProxmoxVE/raw/main/LICENSE
# Source: https://huggingface.co/omko-ai/Qwen4-35B-A3B-PTL-GGUF

source /dev/stdin <<<"$FUNCTIONS_FILE_PATH"
color
verb_ip6
catch_errors
setting_up_container
network_check
update_os

PTL_REPO="omko-ai/Qwen4-35B-A3B-PTL-GGUF"
GGUF_REPO="omko-ai/Qwen4-35B-A3B-llama_cpp-GGUF"
RUNTIME_FILE="runtime/llama-server-ptl-x64.tar.gz"
RUNTIME_SHA256="93493ef8c33561b0f4e7f991ced6149c0662ea51076a63e6dd122c9fad7d2545"
MODEL_FILE="Qwen4-35B-A3B-llama_cpp-IQ2_XS-24.5GB.gguf"

msg_info "Installing Dependencies"
$STD apt install -y \
  curl \
  wget \
  ca-certificates \
  libgomp1 \
  libvulkan1 \
  mesa-vulkan-drivers \
  vulkan-tools
msg_ok "Installed Dependencies"

msg_info "Installing Omko Patched llama.cpp (b12969 + PTL patch)"
mkdir -p /opt/llama.cpp-ptl
$STD wget -q -O /tmp/llama-ptl.tar.gz "https://huggingface.co/${PTL_REPO}/resolve/main/${RUNTIME_FILE}"
if ! echo "${RUNTIME_SHA256}  /tmp/llama-ptl.tar.gz" | sha256sum -c --status; then
  msg_error "Checksum mismatch for ${RUNTIME_FILE}"
  exit 1
fi
$STD tar -xzf /tmp/llama-ptl.tar.gz -C /opt/llama.cpp-ptl --strip-components=1
rm -f /tmp/llama-ptl.tar.gz
msg_ok "Installed Omko Patched llama.cpp"

msg_info "Checking Vulkan"
MESA="$(dpkg-query -W -f='${Version}' mesa-vulkan-drivers 2>/dev/null)"
if vulkaninfo --summary 2>/dev/null | grep -qi "deviceName"; then
  msg_ok "Vulkan device found: $(vulkaninfo --summary 2>/dev/null | grep -i deviceName | head -n1 | sed 's/^[ \t]*//') (Mesa ${MESA}, Omko needs 26.2 or newer)"
else
  msg_warn "No Vulkan device found - check /dev/dri passthrough and host kernel. Mesa ${MESA}, Omko needs 26.2 or newer."
fi

msg_info "Downloading Model (${MODEL_FILE}, ~24.5 GB - this takes a while)"
mkdir -p /opt/qwen4-ptl/models
$STD wget -c -q -O "/opt/qwen4-ptl/models/${MODEL_FILE}" "https://huggingface.co/${GGUF_REPO}/resolve/main/${MODEL_FILE}"
msg_ok "Downloaded Model"

msg_info "Creating Service"
cat <<EOF >/opt/qwen4-ptl/qwen4-ptl.env
MODEL=/opt/qwen4-ptl/models/${MODEL_FILE}
CTX=65536
CACHE_TYPE=q8_0
HOST=0.0.0.0
PORT=8080
# Extra llama-server flags. Omko's own default is only: -ngl 99 -c 16384 -np 1 (draft head is on by default)
EXTRA_ARGS=""
EOF

cat <<'EOF' >/opt/qwen4-ptl/run.sh
#!/usr/bin/env bash
source /opt/qwen4-ptl/qwen4-ptl.env
exec /opt/llama.cpp-ptl/bin/llama-server \
  -m "$MODEL" \
  -ngl 99 -c "$CTX" -np 1 -fa on \
  -ctk "$CACHE_TYPE" -ctv "$CACHE_TYPE" \
  --jinja \
  --temp 1.0 --top-p 0.95 --top-k 20 --min-p 0 \
  --host "$HOST" --port "$PORT" \
  $EXTRA_ARGS
EOF
chmod +x /opt/qwen4-ptl/run.sh

cat <<EOF >/etc/systemd/system/qwen4-ptl.service
[Unit]
Description=Qwen4-35B-A3B (Omko patched llama.cpp for Panther Lake)
After=network.target

[Service]
Type=simple
ExecStart=/opt/qwen4-ptl/run.sh
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF
systemctl enable -q --now qwen4-ptl
msg_ok "Created Service"

motd_ssh
customize
cleanup_lxc
