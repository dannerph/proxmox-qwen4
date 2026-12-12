#!/usr/bin/env bash
_CS_DEFAULT_URL="https://raw.githubusercontent.com/dannerph/proxmox-qwen4/main"
_cs_boot="${COMMUNITY_SCRIPTS_CORE_DIR:-$(dirname "${BASH_SOURCE[0]}")/../../core}/core/build.func"
source "$_cs_boot" 2>/dev/null || source <(curl -fsSL "${COMMUNITY_SCRIPTS_CORE_URL:-https://raw.githubusercontent.com/community-scripts/core/main}/core/build.func")
# Copyright (c) 2021-2026 community-scripts ORG
# Author: Philipp
# License: MIT | https://github.com/community-scripts/ProxmoxVE/raw/main/LICENSE
# Source: https://huggingface.co/omko-ai/Qwen4-35B-A3B-llama_cpp-GGUF

APP="Qwen4"
var_tags="${var_tags:-ai;llm}"
var_cpu="${var_cpu:-8}"
var_ram="${var_ram:-20480}"
var_disk="${var_disk:-40}"
var_os="${var_os:-ubuntu}"
var_version="${var_version:-26.04}"
var_unprivileged="${var_unprivileged:-1}"
var_arm64="${var_arm64:-no}"
var_gpu="${var_gpu:-yes}"

header_info "$APP"
variables
color
catch_errors

function update_script() {
  header_info
  check_container_storage
  check_container_resources

  if [[ ! -d /opt/llama.cpp ]]; then
    msg_error "No ${APP} Installation Found!"
    exit
  fi

  if check_for_gh_release "llama-cpp" "ggml-org/llama.cpp"; then
    msg_info "Stopping Service"
    systemctl stop qwen4
    msg_ok "Stopped Service"

    CLEAN_INSTALL=1 fetch_and_deploy_gh_release "llama-cpp" "ggml-org/llama.cpp" "prebuild" "latest" "/opt/llama.cpp" "llama-*-bin-ubuntu-vulkan-x64.tar.gz"

    msg_info "Starting Service"
    systemctl start qwen4
    msg_ok "Started Service"
    msg_ok "Updated successfully!"
  fi
  exit
}

start
build_container
description

msg_ok "Completed Successfully!\n"
echo -e "${CREATING}${GN}${APP} setup has been successfully initialized!${CL}"
echo -e "${INFO}${YW} The model (~25.5 GB) is downloaded during install. The service needs a minute to load it.${CL}"
echo -e "${INFO}${YW} Access the web UI / OpenAI-compatible API at:${CL}"
echo -e "${TAB}${GATEWAY}${BGN}http://${IP}:8080${CL}"
echo -e "${INFO}${YW} Host tip: to let the iGPU address 20 GiB of shared RAM, add${CL}"
echo -e "${TAB}${BGN}ttm.pages_limit=5242880${CL}${YW} to the Proxmox host kernel cmdline and reboot.${CL}"
