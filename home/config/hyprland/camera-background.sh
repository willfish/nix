# shellcheck shell=bash
# Virtual camera background blur and image replacement via OBS Studio +
# obs-backgroundremoval. Configured on demand so OBS does not run when idle,
# or kept running explicitly for video calls.

config_dir="${XDG_CONFIG_HOME:-$HOME/.config}/hyprland"
state_file="$config_dir/camera-background"
backgrounds_dir="${HYPR_CAMERA_BG_DIR:-$HOME/Pictures/CameraBackgrounds}"
runtime_dir="${XDG_RUNTIME_DIR:?}/hypr-camera-bg"
obs_pid_file="$runtime_dir/obs.pid"
obs_owned_file="$runtime_dir/record-owned"
obs_log_file="$runtime_dir/obs.log"
obs_config_dir="${XDG_CONFIG_HOME:-$HOME/.config}/obs-studio"
profile_name="VirtualCam"
collection_name="VirtualCam"
scene_name="Camera"

mkdir -p "$config_dir" "$runtime_dir"
chmod 700 "$runtime_dir"

current_mode() {
  if [[ -f $state_file ]]; then
    local val
    val=$(<"$state_file")
    if [[ -n $val ]]; then
      printf '%s\n' "$val"
      return
    fi
  fi
  printf '%s\n' "off"
}

is_loopback_device() {
  local dev=$1 name driver
  name=$(cat "/sys/class/video4linux/${dev##*/}/name" 2>/dev/null || true)
  if [[ $name == "OBS Virtual Camera" || $name == "OBS Cam" ]]; then
    return 0
  fi
  driver=$(v4l2-ctl -D -d "$dev" 2>/dev/null | awk -F': ' '/Driver name/{print $2; exit}' || true)
  [[ $driver == "v4l2 loopback" ]]
}

device_has_capture() {
  local dev=$1
  v4l2-ctl -D -d "$dev" 2>/dev/null |
    awk '/Device Caps/{in_caps=1; next} in_caps && /^[^[:space:]]/{in_caps=0} in_caps {print}' |
    grep -q 'Video Capture'
}

loopback_device() {
  local dev fallback="" name driver
  for dev in /dev/video*; do
    [[ -c $dev ]] || continue
    name=$(cat "/sys/class/video4linux/${dev##*/}/name" 2>/dev/null || true)
    if [[ $name == "OBS Virtual Camera" || $name == "OBS Cam" ]]; then
      printf '%s\n' "$dev"
      return 0
    fi
    driver=$(v4l2-ctl -D -d "$dev" 2>/dev/null | awk -F': ' '/Driver name/{print $2; exit}' || true)
    if [[ $driver == "v4l2 loopback" && -z $fallback ]]; then
      fallback=$dev
    fi
  done
  if [[ -n $fallback ]]; then
    printf '%s\n' "$fallback"
    return 0
  fi
  return 1
}

active_virtual_device() {
  local dev
  dev=$(loopback_device) || return 1
  if device_has_capture "$dev"; then
    printf '%s\n' "$dev"
    return 0
  fi
  return 1
}

physical_camera_device() {
  local preferred=/dev/v4l/by-id/usb-Razer_Inc_Razer_Kiyo_Pro_Ultra-video-index0
  if [[ -c $preferred ]]; then
    readlink -f "$preferred"
    return 0
  fi

  local dev index
  for dev in /dev/video*; do
    [[ -c $dev ]] || continue
    if is_loopback_device "$dev"; then
      continue
    fi
    index=$(cat "/sys/class/video4linux/${dev##*/}/index" 2>/dev/null || echo 1)
    if [[ $index == 0 ]] && device_has_capture "$dev"; then
      printf '%s\n' "$dev"
      return 0
    fi
  done
  return 1
}

set_ini_key() {
  local file=$1 section=$2 key=$3 value=$4 tmp
  tmp=$(mktemp)
  awk -v sec="[$section]" -v k="$key" -v v="$value" '
    BEGIN { in_sec = 0; found_sec = 0; written = 0 }
    /^\[.*\]$/ {
      if (in_sec && !written) {
        print k "=" v
        written = 1
      }
      in_sec = ($0 == sec)
      if (in_sec) found_sec = 1
      print
      next
    }
    {
      if (in_sec && index($0, k "=") == 1) {
        if (!written) {
          print k "=" v
          written = 1
        }
        next
      }
      print
    }
    END {
      if (in_sec && !written) {
        print k "=" v
      } else if (!found_sec) {
        if (NR > 0) print ""
        print sec
        print k "=" v
      }
    }
  ' "$file" >"$tmp"
  mv "$tmp" "$file"
}

ensure_obs_base_config() {
  mkdir -p "$obs_config_dir"
  local user_ini="$obs_config_dir/user.ini"
  local global_ini="$obs_config_dir/global.ini"

  if [[ ! -f $global_ini ]]; then
    cat >"$global_ini" <<EOF
[General]
MaxLogs=10
EnableAutoUpdates=false

[Video]
Renderer=OpenGL

[Locations]
Configuration=${XDG_CONFIG_HOME:-$HOME/.config}
SceneCollections=${XDG_CONFIG_HOME:-$HOME/.config}
Profiles=${XDG_CONFIG_HOME:-$HOME/.config}
PluginManagerSettings=${XDG_CONFIG_HOME:-$HOME/.config}
EOF
  fi

  if [[ ! -f $user_ini ]]; then
    cat >"$user_ini" <<'EOF'
[General]
FirstRun=false
ConfirmOnExit=false

[BasicWindow]
SysTrayEnabled=true
SysTrayWhenStarted=false
EOF
  else
    set_ini_key "$user_ini" General FirstRun false
    set_ini_key "$user_ini" General ConfirmOnExit false
    set_ini_key "$user_ini" BasicWindow SysTrayEnabled true
  fi
}

sync_obs_profile() {
  local profile_dir="$obs_config_dir/basic/profiles/$profile_name"
  local profile_ini="$profile_dir/basic.ini"
  mkdir -p "$profile_dir"
  if [[ ! -f $profile_ini ]]; then
    cat >"$profile_ini" <<EOF
[General]
Name=$profile_name

[Video]
BaseCX=1280
BaseCY=720
OutputCX=1280
OutputCY=720
FPSType=0
FPSCommon=30
FPSInt=30
FPSNum=30
FPSDen=1
ScaleType=bicubic
ColorFormat=NV12
ColorSpace=709
ColorRange=Partial

[Audio]
SampleRate=48000
ChannelSetup=Stereo
EOF
  fi
}

write_default_scene() {
  local scene_file=$1 camera_dev=$2 bg_file=$3 bg_visible=$4 blur_val=$5
  jq -n \
    --arg name "$collection_name" \
    --arg scene "$scene_name" \
    --arg camera_dev "$camera_dev" \
    --arg bg_file "$bg_file" \
    --argjson bg_visible "$bg_visible" \
    --argjson blur_val "$blur_val" \
    '{
      current_scene: $scene,
      current_program_scene: $scene,
      scene_order: [{ name: $scene }],
      name: $name,
      sources: [
        {
          name: $scene,
          uuid: "7b648f20-4f7c-4f2d-9c8a-000000000001",
          id: "scene",
          versioned_id: "scene",
          settings: {
            id_counter: 3,
            custom_size: false,
            items: [
              {
                name: "Background",
                source_uuid: "7b648f20-4f7c-4f2d-9c8a-000000000002",
                visible: $bg_visible,
                locked: false,
                rot: 0.0,
                align: 5,
                bounds_type: 3,
                bounds_align: 0,
                bounds_crop: true,
                crop_left: 0,
                crop_top: 0,
                crop_right: 0,
                crop_bottom: 0,
                id: 1,
                pos: { x: 0.0, y: 0.0 },
                scale: { x: 1.0, y: 1.0 },
                bounds: { x: 1280.0, y: 720.0 }
              },
              {
                name: "Webcam",
                source_uuid: "7b648f20-4f7c-4f2d-9c8a-000000000003",
                visible: true,
                locked: false,
                rot: 0.0,
                align: 5,
                bounds_type: 3,
                bounds_align: 0,
                bounds_crop: true,
                crop_left: 0,
                crop_top: 0,
                crop_right: 0,
                crop_bottom: 0,
                id: 2,
                pos: { x: 0.0, y: 0.0 },
                scale: { x: 1.0, y: 1.0 },
                bounds: { x: 1280.0, y: 720.0 }
              }
            ]
          },
          enabled: true,
          muted: false,
          volume: 1.0,
          mixers: 0
        },
        {
          name: "Background",
          uuid: "7b648f20-4f7c-4f2d-9c8a-000000000002",
          id: "image_source",
          versioned_id: "image_source",
          settings: {
            file: $bg_file
          },
          enabled: true,
          muted: false,
          volume: 1.0,
          mixers: 0
        },
        {
          name: "Webcam",
          uuid: "7b648f20-4f7c-4f2d-9c8a-000000000003",
          id: "v4l2_input",
          versioned_id: "v4l2_input",
          settings: {
            device_id: $camera_dev,
            pixelformat: 1196444237,
            resolution: 83886800,
            framerate: 65566,
            auto_reset: true
          },
          enabled: true,
          muted: false,
          volume: 1.0,
          mixers: 0,
          filters: [
            {
              name: "Background Removal",
              uuid: "7b648f20-4f7c-4f2d-9c8a-000000000004",
              id: "background_removal",
              versioned_id: "background_removal",
              enabled: true,
              settings: {
                model_select: "models/rvm_mobilenetv3_fp32.with_runtime_opt.ort",
                useGPU: "cpu",
                numThreads: 4,
                blur_background: $blur_val,
                enable_threshold: true,
                smooth_contour: 0.5,
                feather: 0.2,
                mask_every_x_frames: 1
              }
            }
          ]
        }
      ],
      transitions: []
    }' >"$scene_file"
}

sync_obs_scene() {
  local mode=$1 camera_dev bg_file="" bg_visible=false blur_val=12
  camera_dev=$(physical_camera_device) || return 1

  if [[ $mode == blur ]]; then
    bg_file=""
    bg_visible=false
    blur_val=12
  elif [[ -f $mode ]]; then
    bg_file=$mode
    bg_visible=true
    blur_val=0
  else
    return 1
  fi

  local scenes_dir="$obs_config_dir/basic/scenes"
  local scene_file="$scenes_dir/$collection_name.json"
  mkdir -p "$scenes_dir"

  if [[ -f $scene_file ]] && jq -e '
      (.sources // []) | any(.name == "Webcam" and .id == "v4l2_input")
      and any(.name == "Background" and .id == "image_source")
    ' "$scene_file" >/dev/null 2>&1; then
    local tmp
    tmp=$(mktemp)
    jq \
      --arg camera_dev "$camera_dev" \
      --arg bg_file "$bg_file" \
      --argjson bg_visible "$bg_visible" \
      --argjson blur_val "$blur_val" \
      '
      .sources |= map(
        if .id == "scene" and (.settings.items | type == "array") then
          .settings.items |= map(
            if .name == "Background" then .visible = $bg_visible else . end
          )
        elif .name == "Background" and .id == "image_source" then
          .settings.file = $bg_file
        elif .name == "Webcam" and .id == "v4l2_input" then
          .settings.device_id = $camera_dev
          | .filters = ((.filters // []) | map(
              if .id == "background_removal" then
                .enabled = true
                | .settings.blur_background = (
                    if $blur_val == 0 then 0
                    elif ((.settings.blur_background // 0) > 0) then .settings.blur_background
                    else $blur_val
                    end
                  )
              else . end
            ))
        else . end
      )
      ' "$scene_file" >"$tmp"
    mv "$tmp" "$scene_file"
  else
    write_default_scene "$scene_file" "$camera_dev" "$bg_file" "$bg_visible" "$blur_val"
  fi
}

clear_obs_sentinel() {
  rm -rf "$obs_config_dir/.sentinel" 2>/dev/null || true
}

managed_obs_running() {
  [[ -f $obs_pid_file ]] || return 1
  local pid
  pid=$(<"$obs_pid_file")
  [[ $pid =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null
}

stop_managed_obs() {
  if [[ -f $obs_pid_file ]]; then
    local pid i=0
    pid=$(<"$obs_pid_file")
    if [[ $pid =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null; then
      kill -TERM "$pid" 2>/dev/null || true
      while kill -0 "$pid" 2>/dev/null && ((i < 50)); do
        sleep 0.1
        i=$((i + 1))
      done
      if kill -0 "$pid" 2>/dev/null; then
        kill -KILL "$pid" 2>/dev/null || true
      fi
    fi
    rm -f "$obs_pid_file"
  fi
  rm -f "$obs_owned_file"
  clear_obs_sentinel
}

wait_virtual_camera() {
  local pid=$1 i=0 dev
  while ((i < 120)); do
    if dev=$(active_virtual_device); then
      printf '%s\n' "$dev"
      return 0
    fi
    if ! kill -0 "$pid" 2>/dev/null; then
      return 1
    fi
    sleep 0.1
    i=$((i + 1))
  done
  return 1
}

start_virtual_camera() {
  local mode=${1:-}
  if [[ -z $mode ]]; then
    mode=$(current_mode)
  fi
  if [[ $mode == off ]]; then
    return 1
  fi
  if [[ $mode != blur && ! -f $mode ]]; then
    notify-send -u critical -t 5000 "Camera background" "Saved background image is missing: $mode"
    return 2
  fi
  if ! loopback_device >/dev/null; then
    return 2
  fi

  local dev
  if dev=$(active_virtual_device); then
    printf '%s\n' "$dev"
    return 0
  fi

  ensure_obs_base_config
  sync_obs_profile
  sync_obs_scene "$mode" || return 2
  clear_obs_sentinel

  obs \
    --profile "$profile_name" \
    --collection "$collection_name" \
    --scene "$scene_name" \
    --startvirtualcam \
    --minimize-to-tray \
    --disable-missing-files-check \
    </dev/null >"$obs_log_file" 2>&1 &
  local pid=$!
  printf '%s\n' "$pid" >"$obs_pid_file"

  if dev=$(wait_virtual_camera "$pid"); then
    printf '%s\n' "$dev"
    return 0
  fi
  stop_managed_obs
  return 2
}

cmd_ensure() {
  local dev mode
  if dev=$(active_virtual_device); then
    printf '%s\n' "$dev"
    return 0
  fi

  mode=$(current_mode)
  if [[ $mode == off ]]; then
    return 1
  fi

  if dev=$(start_virtual_camera "$mode"); then
    : >"$obs_owned_file"
    printf '%s\n' "$dev"
    return 0
  fi
  return 2
}

cmd_release() {
  if [[ -f $obs_owned_file ]]; then
    stop_managed_obs
  fi
}

cmd_set() {
  local target=${1:-}
  if [[ -z $target ]]; then
    printf 'Usage: hypr-camera-bg set off|blur|<image-path>\n' >&2
    return 1
  fi
  if [[ $target != off && $target != blur ]]; then
    if [[ ! -f $target ]]; then
      printf 'Image not found: %s\n' "$target" >&2
      return 1
    fi
    target=$(readlink -f "$target")
  fi
  printf '%s\n' "$target" >"$state_file"

  if [[ $target == off ]]; then
    stop_managed_obs
    notify-send -t 2500 "Camera background" "Off (raw camera)."
    return 0
  fi

  local label=$target
  if [[ $target == blur ]]; then
    label="Blur"
  else
    label=$(basename "$target")
  fi

  if managed_obs_running; then
    stop_managed_obs
    if start_virtual_camera "$target" >/dev/null; then
      notify-send -t 2500 "Camera background" "Updated virtual camera: $label"
    else
      notify-send -u critical -t 5000 "Camera background" "Saved ($label), but virtual camera did not restart."
      return 1
    fi
  else
    notify-send -t 2500 "Camera background" "Selected: $label (starts on demand when recording)."
  fi
}

loopback_unavailable_reason() {
  if loopback_device >/dev/null; then
    printf '%s\n' "OBS virtual camera did not start."
    return
  fi
  local running mod_root=/run/current-system/kernel-modules/lib/modules
  running=$(uname -r)
  if [[ -d $mod_root ]] && find -L "$mod_root" -name 'v4l2loopback.ko*' -print -quit 2>/dev/null | grep -q .; then
    if [[ ! -d "$mod_root/$running" ]]; then
      printf '%s\n' "Reboot to load v4l2loopback on the new kernel."
    else
      printf '%s\n' "v4l2loopback is installed but not loaded (try 'sudo modprobe v4l2loopback')."
    fi
    return
  fi
  printf '%s\n' "v4l2loopback is not enabled (run 'nh os switch .')."
}

cmd_status() {
  local mode dev
  mode=$(current_mode)
  if dev=$(active_virtual_device); then
    printf 'mode=%s active=yes device=%s\n' "$mode" "$dev"
  elif loopback_device >/dev/null; then
    printf 'mode=%s active=no loopback=ready\n' "$mode"
  else
    printf 'mode=%s active=no loopback=missing\n' "$mode"
  fi
}

cmd_open() {
  local mode
  mode=$(current_mode)
  if [[ $mode == off ]]; then
    mode=blur
  fi
  ensure_obs_base_config
  sync_obs_profile
  sync_obs_scene "$mode" || true
  clear_obs_sentinel
  stop_managed_obs
  nohup obs \
    --profile "$profile_name" \
    --collection "$collection_name" \
    --scene "$scene_name" \
    --disable-missing-files-check \
    </dev/null >"$obs_log_file" 2>&1 &
}

cmd_menu() {
  local mode running=no
  mode=$(current_mode)
  if active_virtual_device >/dev/null; then
    running=yes
  fi

  local -a labels=() values=()
  local marker

  marker=$([[ $mode == off ]] && printf '● ' || printf '  ')
  labels+=("${marker}Off (raw camera)")
  values+=("set:off")

  marker=$([[ $mode == blur ]] && printf '● ' || printf '  ')
  labels+=("${marker}Blur background")
  values+=("set:blur")

  mkdir -p "$backgrounds_dir"
  local img
  while IFS= read -r -d '' img; do
    marker=$([[ $mode == "$img" ]] && printf '● ' || printf '  ')
    labels+=("${marker}Image: $(basename "$img")")
    values+=("set:$img")
  done < <(
    find "$backgrounds_dir" -maxdepth 2 -type f \
      \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \) \
      -print0 | sort -z
  )

  if [[ $running == yes ]]; then
    labels+=("  Stop virtual camera")
    values+=("stop:")
  elif [[ $mode != off ]]; then
    labels+=("  Start virtual camera now (for calls)")
    values+=("start:")
  fi

  labels+=("  Open OBS VirtualCam settings")
  values+=("open:")

  hypr-theme-seed >/dev/null 2>&1 || true
  local -a fuzzel_args=(--dmenu0 --index --match-mode=fzf --no-sort --width=55 --prompt "Camera BG > ")
  if [[ -n ${HYPR_CAMERA_BG_FUZZEL_CONFIG:-} && -f $HYPR_CAMERA_BG_FUZZEL_CONFIG ]]; then
    fuzzel_args+=(--config "$HYPR_CAMERA_BG_FUZZEL_CONFIG")
  fi

  local idx
  if ! idx=$(printf '%s\0' "${labels[@]}" | fuzzel "${fuzzel_args[@]}"); then
    return 0
  fi
  [[ $idx =~ ^[0-9]+$ ]] || return 0
  ((idx < ${#values[@]})) || return 0

  local choice=${values[idx]}
  local action=${choice%%:*}
  local arg=${choice#*:}
  case $action in
  set)
    cmd_set "$arg"
    ;;
  start)
    if start_virtual_camera >/dev/null; then
      notify-send -t 2500 "Camera background" "Virtual camera started."
    else
      notify-send -u critical -t 6000 "Camera background" "$(loopback_unavailable_reason)"
    fi
    ;;
  stop)
    stop_managed_obs
    notify-send -t 2500 "Camera background" "Virtual camera stopped."
    ;;
  open)
    cmd_open
    ;;
  esac
}

case ${1:-status} in
status)
  cmd_status
  ;;
reason)
  loopback_unavailable_reason
  ;;
device)
  active_virtual_device
  ;;
physical-device)
  physical_camera_device
  ;;
ensure)
  cmd_ensure
  ;;
release)
  cmd_release
  ;;
set)
  shift
  cmd_set "${1:-}"
  ;;
start)
  mode=$(current_mode)
  if [[ $mode == off ]]; then
    mode=blur
    printf '%s\n' "$mode" >"$state_file"
  fi
  start_virtual_camera "$mode"
  ;;
stop)
  stop_managed_obs
  ;;
open)
  cmd_open
  ;;
menu)
  cmd_menu
  ;;
*)
  printf 'Usage: hypr-camera-bg status|set|start|stop|open|menu|device|ensure|release\n' >&2
  exit 1
  ;;
esac
