{
  lib,
  writeShellApplication,
  esphome,
  dummySecrets,
  yaml ? null,
  passthru ? { },
}:
writeShellApplication {
  name = "satellite-firmware";
  runtimeInputs = [ esphome ];
  inherit passthru;
  text = ''
    cache="''${XDG_CACHE_HOME:-$HOME/.cache}/satellite-firmware"
    secrets="''${XDG_CONFIG_HOME:-$HOME/.config}/satellite-firmware/secrets.yaml"
    config=${if yaml == null then ''""'' else yaml}
    command="" port=""

    usage() {
      echo "usage: satellite-firmware ${
        lib.optionalString (yaml == null) "--config FILE "
      }{flash|ota|logs|config|compile} [--port DEV] [--secrets FILE]" >&2
      exit 2
    }

    while [ $# -gt 0 ]; do
      case $1 in
        ${lib.optionalString (yaml == null) "--config) [ $# -ge 2 ] || usage; config=$2; shift 2 ;;"}
        --port) [ $# -ge 2 ] || usage; port=$2; shift 2 ;;
        --secrets) [ $# -ge 2 ] || usage; secrets=$2; shift 2 ;;
        flash | ota | logs | config | compile) command=$1; shift ;;
        *) usage ;;
      esac
    done
    [ -n "$command" ] && [ -n "$config" ] || usage

    node=$(basename "$config" .yaml)
    [[ $node =~ ^[0-9a-z]{32}-(.*)$ ]] && node=''${BASH_REMATCH[1]}
    work="$cache/build/$node"
    mkdir -p "$work"
    chmod 0700 "$work"
    install -m 0644 "$config" "$work/$node.yaml"
    trap 'rm -f "$work/secrets.yaml"' EXIT
    trap 'exit 129' HUP
    trap 'exit 130' INT
    trap 'exit 143' TERM

    if [ -e "$secrets" ]; then
      install -m 0600 "$secrets" "$work/secrets.yaml"
    elif [ "$command" = config ]; then
      install -m 0600 ${dummySecrets} "$work/secrets.yaml"
    else
      echo "satellite-firmware: $secrets not found (keys: wifi_ssid, wifi_password, api_key)" >&2
      exit 2
    fi

    export ESPHOME_ESP_IDF_PREFIX="$cache/idf"
    cd "$work"
    device=()
    [ -z "$port" ] || device=(--device "$port")
    case $command in
      flash) esphome run "$node.yaml" --no-logs "''${device[@]}" ;;
      ota) esphome run "$node.yaml" --no-logs --device OTA ;;
      logs) esphome logs "$node.yaml" --device "''${port:-OTA}" ;;
      config) esphome config "$node.yaml" ;;
      compile)
        esphome compile "$node.yaml"
        echo "$work/.esphome/build/$node/build/firmware.factory.bin"
        ;;
    esac
  '';
}
