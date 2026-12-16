# shellcheck shell=bash
# Virtual camera background blur and image replacement via OBS Studio +
# obs-backgroundremoval. Configured on demand so OBS does not run when idle,
# or kept running explicitly for video calls.

config_dir="${XDG_CONFIG_HOME:-$HOME/.config}/hyprland"
state_file="$config_dir/camera-background"
settings_file="$config_dir/camera-background.json"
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

default_settings_json() {
  jq -nc '{
    mode: "off",
    image: "",
    camera: "auto",
    model: "models/rvm_mobilenetv3_fp32.with_runtime_opt.ort",
    blur: 12,
    threshold: 0.5,
    smooth: 0.5,
    feather: 0.2,
    mirror: false
  }'
}

read_settings_json() {
  local defaults raw
  defaults=$(default_settings_json)
  if [[ -f $settings_file ]] && jq -e 'type == "object"' "$settings_file" >/dev/null 2>&1; then
    jq -nc --argjson d "$defaults" --slurpfile s "$settings_file" '$d + ($s[0] // {})'
    return
  fi

  # One-time migration from the plain-text state file.
  if [[ -f $state_file ]]; then
    raw=$(<"$state_file")
    if [[ $raw == blur ]]; then
      jq -nc --argjson d "$defaults" '$d + {mode: "blur"}'
      return
    elif [[ -n $raw && $raw != off && -f $raw ]]; then
      jq -nc --argjson d "$defaults" --arg img "$raw" '$d + {mode: "image", image: $img}'
      return
    fi
  fi
  printf '%s\n' "$defaults"
}

write_settings_json() {
  local json=$1 tmp mode image
  tmp=$(mktemp)
  printf '%s\n' "$json" | jq '.' >"$tmp"
  mv "$tmp" "$settings_file"

  mode=$(printf '%s' "$json" | jq -r '.mode // "off"')
  image=$(printf '%s' "$json" | jq -r '.image // ""')
  if [[ $mode == image && -n $image ]]; then
    printf '%s\n' "$image" >"$state_file"
  else
    printf '%s\n' "$mode" >"$state_file"
  fi
}

current_mode() {
  local json mode image
  json=$(read_settings_json)
  mode=$(printf '%s' "$json" | jq -r '.mode // "off"')
  image=$(printf '%s' "$json" | jq -r '.image // ""')
  if [[ $mode == image ]]; then
    printf '%s\n' "$image"
  else
    printf '%s\n' "$mode"
  fi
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
  local configured=${1:-}
  if [[ -z $configured ]]; then
    configured=$(read_settings_json | jq -r '.camera // "auto"')
  fi

  if [[ -n $configured && $configured != auto && -c $configured ]]; then
    local resolved
    resolved=$(readlink -f "$configured")
    if ! is_loopback_device "$resolved" && device_has_capture "$resolved"; then
      printf '%s\n' "$resolved"
      return 0
    fi
  fi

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

list_physical_cameras_json() {
  local -a entries=()
  local dev index name stable link target
  entries+=("$(jq -nc '{value: "auto", label: "Auto (Razer Kiyo / built-in)"}')")

  for dev in /dev/video*; do
    [[ -c $dev ]] || continue
    if is_loopback_device "$dev"; then
      continue
    fi
    index=$(cat "/sys/class/video4linux/${dev##*/}/index" 2>/dev/null || echo 1)
    if [[ $index != 0 ]] || ! device_has_capture "$dev"; then
      continue
    fi
    name=$(cat "/sys/class/video4linux/${dev##*/}/name" 2>/dev/null || printf '%s' "$dev")
    stable=$dev
    if [[ -d /dev/v4l/by-id ]]; then
      for link in /dev/v4l/by-id/*; do
        [[ -L $link ]] || continue
        target=$(readlink -f "$link" 2>/dev/null || true)
        if [[ $target == "$dev" ]]; then
          stable=$link
          break
        fi
      done
    fi
    entries+=("$(jq -nc --arg v "$stable" --arg l "$name" '{value: $v, label: $l}')")
  done

  printf '%s\n' "${entries[@]}" | jq -sc '.'
}

list_images_json() {
  mkdir -p "$backgrounds_dir"
  local -a entries=()
  local img base stem label
  while IFS= read -r -d '' img; do
    base=$(basename "$img")
    stem=${base%.*}
    label=${stem//-/ }
    label=${label//_/ }
    label="${label^}"
    entries+=("$(jq -nc --arg p "$img" --arg n "$base" --arg l "$label" '{path: $p, name: $n, label: $l}')")
  done < <(
    find "$backgrounds_dir" -maxdepth 2 -type f \
      \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \) \
      -print0 | sort -z
  )

  if ((${#entries[@]} == 0)); then
    printf '[]\n'
  else
    printf '%s\n' "${entries[@]}" | jq -sc '.'
  fi
}

models_json() {
  jq -nc '[
    {value: "models/rvm_mobilenetv3_fp32.with_runtime_opt.ort", label: "RVM MobileNetV3 (balanced)"},
    {value: "models/selfie_segmentation.with_runtime_opt.ort", label: "Selfie Segmentation (fast)"},
    {value: "models/mediapipe.with_runtime_opt.ort", label: "MediaPipe (fast)"},
    {value: "models/pphumanseg_fp32.with_runtime_opt.ort", label: "PPHumanSeg (medium)"},
    {value: "models/selfie_multiclass_256x256.with_runtime_opt.ort", label: "Selfie Multiclass (detailed)"},
    {value: "models/bria_rmbg_1_4_qint8.with_runtime_opt.ort", label: "BRIA RMBG 1.4 (highest quality)"}
  ]'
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
  local scene_file=$1 camera_dev=$2 bg_file=$3 bg_visible=$4 blur_val=$5 model=$6 threshold=$7 smooth=$8 feather=$9 mirror=${10}
  jq -n \
    --arg name "$collection_name" \
    --arg scene "$scene_name" \
    --arg camera_dev "$camera_dev" \
    --arg bg_file "$bg_file" \
    --arg model "$model" \
    --argjson bg_visible "$bg_visible" \
    --argjson blur_val "$blur_val" \
    --argjson threshold "$threshold" \
    --argjson smooth "$smooth" \
    --argjson feather "$feather" \
    --argjson mirror "$mirror" \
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
                align: (if $mirror then 0 else 5 end),
                bounds_type: (if $mirror then 0 else 3 end),
                bounds_align: 0,
                bounds_crop: (if $mirror then false else true end),
                crop_left: 0,
                crop_top: 0,
                crop_right: 0,
                crop_bottom: 0,
                id: 2,
                pos: (if $mirror then { x: 640.0, y: 360.0 } else { x: 0.0, y: 0.0 } end),
                scale: { x: (if $mirror then -1.0 else 1.0 end), y: 1.0 },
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
                model_select: $model,
                useGPU: "cpu",
                numThreads: 4,
                blur_background: $blur_val,
                enable_threshold: true,
                threshold: $threshold,
                smooth_contour: $smooth,
                feather: $feather,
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
  local json mode image camera_pref camera_dev bg_file="" bg_visible=false blur_val=12
  local model threshold smooth feather mirror
  json=$(read_settings_json)
  mode=${1:-$(printf '%s' "$json" | jq -r '.mode // "off"')}
  image=$(printf '%s' "$json" | jq -r '.image // ""')
  camera_pref=$(printf '%s' "$json" | jq -r '.camera // "auto"')
  model=$(printf '%s' "$json" | jq -r '.model // "models/rvm_mobilenetv3_fp32.with_runtime_opt.ort"')
  blur_val=$(printf '%s' "$json" | jq -r '.blur // 12')
  threshold=$(printf '%s' "$json" | jq -r '.threshold // 0.5')
  smooth=$(printf '%s' "$json" | jq -r '.smooth // 0.5')
  feather=$(printf '%s' "$json" | jq -r '.feather // 0.2')
  mirror=$(printf '%s' "$json" | jq -r 'if .mirror then "true" else "false" end')

  camera_dev=$(physical_camera_device "$camera_pref") || return 1

  if [[ $mode == blur ]]; then
    bg_file=""
    bg_visible=false
  elif [[ $mode == image && -f $image ]]; then
    bg_file=$image
    bg_visible=true
    blur_val=0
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
      --arg model "$model" \
      --argjson bg_visible "$bg_visible" \
      --argjson blur_val "$blur_val" \
      --argjson threshold "$threshold" \
      --argjson smooth "$smooth" \
      --argjson feather "$feather" \
      --argjson mirror "$mirror" \
      '
      .sources |= map(
        if .id == "scene" and (.settings.items | type == "array") then
          .settings.items |= map(
            if .name == "Background" then
              .visible = $bg_visible
            elif .name == "Webcam" then
              .align = (if $mirror then 0 else 5 end)
              | .bounds_type = (if $mirror then 0 else 3 end)
              | .bounds_crop = (if $mirror then false else true end)
              | .pos = (if $mirror then { x: 640.0, y: 360.0 } else { x: 0.0, y: 0.0 } end)
              | .scale = { x: (if $mirror then -1.0 else 1.0 end), y: 1.0 }
              | .bounds = { x: 1280.0, y: 720.0 }
            else . end
          )
        elif .name == "Background" and .id == "image_source" then
          .settings.file = $bg_file
        elif .name == "Webcam" and .id == "v4l2_input" then
          .settings.device_id = $camera_dev
          | .filters = ((.filters // []) | map(
              if .id == "background_removal" then
                .enabled = true
                | .settings.model_select = $model
                | .settings.blur_background = $blur_val
                | .settings.enable_threshold = true
                | .settings.threshold = $threshold
                | .settings.smooth_contour = $smooth
                | .settings.feather = $feather
              else . end
            ))
        else . end
      )
      ' "$scene_file" >"$tmp"
    mv "$tmp" "$scene_file"
  else
    write_default_scene "$scene_file" "$camera_dev" "$bg_file" "$bg_visible" "$blur_val" "$model" "$threshold" "$smooth" "$feather" "$mirror"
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
  local target=${1:-} json updated
  if [[ -z $target ]]; then
    printf 'Usage: hypr-camera-bg set off|blur|<image-path>\n' >&2
    return 1
  fi
  json=$(read_settings_json)
  if [[ $target == off ]]; then
    updated=$(printf '%s' "$json" | jq -c '.mode = "off"')
  elif [[ $target == blur ]]; then
    updated=$(printf '%s' "$json" | jq -c '.mode = "blur"')
  else
    if [[ ! -f $target ]]; then
      printf 'Image not found: %s\n' "$target" >&2
      return 1
    fi
    target=$(readlink -f "$target")
    updated=$(printf '%s' "$json" | jq -c --arg img "$target" '.mode = "image" | .image = $img')
  fi
  write_settings_json "$updated"

  if [[ $target == off ]]; then
    stop_managed_obs
    notify-send -t 2500 "Camera background" "Off (raw camera)."
    return 0
  fi

  ensure_obs_base_config
  sync_obs_profile
  sync_obs_scene || true

  local label=$target
  if [[ $target == blur ]]; then
    label="Blur"
  else
    label=$(basename "$target")
  fi

  if managed_obs_running; then
    stop_managed_obs
    if start_virtual_camera >/dev/null; then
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

cmd_state_json() {
  local settings active=false dev="" loopback="missing" reason="" resolved_cam=""
  local cameras images models
  settings=$(read_settings_json)
  if dev=$(active_virtual_device); then
    active=true
    loopback="ready"
  elif dev=$(loopback_device); then
    active=false
    loopback="ready"
  else
    active=false
    loopback="missing"
    reason=$(loopback_unavailable_reason)
  fi
  resolved_cam=$(physical_camera_device || true)
  cameras=$(list_physical_cameras_json)
  images=$(list_images_json)
  models=$(models_json)

  jq -nc \
    --argjson settings "$settings" \
    --argjson active "$active" \
    --arg device "$dev" \
    --arg loopback "$loopback" \
    --arg reason "$reason" \
    --arg resolvedCamera "$resolved_cam" \
    --arg backgroundsDir "$backgrounds_dir" \
    --argjson cameras "$cameras" \
    --argjson images "$images" \
    --argjson models "$models" \
    '{
      settings: $settings,
      active: $active,
      device: $device,
      loopback: $loopback,
      reason: $reason,
      resolvedCamera: $resolvedCamera,
      backgroundsDir: $backgroundsDir,
      cameras: $cameras,
      images: $images,
      models: $models
    }'
}

cmd_apply_json() {
  local patch=${1:-} current merged mode image first_img
  if [[ -z $patch ]] || ! printf '%s' "$patch" | jq -e 'type == "object"' >/dev/null 2>&1; then
    printf 'Expected a JSON object\n' >&2
    return 1
  fi
  current=$(read_settings_json)
  merged=$(jq -nc --argjson cur "$current" --argjson p "$patch" '
    ($cur + $p)
    | .mode = (if (.mode == "off" or .mode == "blur" or .mode == "image") then .mode else "off" end)
    | .blur = (((.blur // 12) | tonumber | round) | if . < 1 then 1 elif . > 25 then 25 else . end)
    | .threshold = (((.threshold // 0.5) | tonumber * 100 | round) / 100 | if . < 0.05 then 0.05 elif . > 0.95 then 0.95 else . end)
    | .smooth = (((.smooth // 0.5) | tonumber * 100 | round) / 100 | if . < 0 then 0 elif . > 1 then 1 else . end)
    | .feather = (((.feather // 0.2) | tonumber * 100 | round) / 100 | if . < 0 then 0 elif . > 1 then 1 else . end)
    | .mirror = (.mirror == true)
  ')

  mode=$(printf '%s' "$merged" | jq -r '.mode')
  image=$(printf '%s' "$merged" | jq -r '.image // ""')
  if [[ $mode == image && (-z $image || ! -f $image) ]]; then
    first_img=$(list_images_json | jq -r '.[0].path // ""')
    if [[ -n $first_img ]]; then
      merged=$(printf '%s' "$merged" | jq -c --arg img "$first_img" '.image = $img')
    fi
  fi

  write_settings_json "$merged"

  if [[ $mode == off ]]; then
    stop_managed_obs
  else
    ensure_obs_base_config
    sync_obs_profile
    sync_obs_scene || true
    if managed_obs_running; then
      stop_managed_obs
      start_virtual_camera >/dev/null || true
    fi
  fi

  cmd_state_json
}

cmd_reset() {
  local current defaults merged
  current=$(read_settings_json)
  defaults=$(default_settings_json)
  merged=$(jq -nc --argjson d "$defaults" --argjson c "$current" '$d + {mode: $c.mode, image: $c.image}')
  cmd_apply_json "$merged"
}

cmd_open_folder() {
  mkdir -p "$backgrounds_dir"
  nohup nautilus "$backgrounds_dir" </dev/null >/dev/null 2>&1 &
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
state-json)
  cmd_state_json
  ;;
apply-json)
  shift
  cmd_apply_json "${1:-}"
  ;;
reset)
  cmd_reset
  ;;
open-folder)
  cmd_open_folder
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
    cmd_apply_json '{"mode":"blur"}' >/dev/null
    mode=blur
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
  printf 'Usage: hypr-camera-bg status|reason|state-json|apply-json|reset|open-folder|set|start|stop|open|menu|device|ensure|release\n' >&2
  exit 1
  ;;
esac
