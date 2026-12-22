{
  pkgs,
  esphome,
  yaml,
  mkSatellite,
}:
{
  renderer = pkgs.runCommand "renderer-check" { } (
    pkgs.lib.concatStrings (
      pkgs.lib.mapAttrsToList
        (name: case: ''
          echo "case ${name}"
          diff -u ${pkgs.writeText "${name}.expected" case.expected} ${pkgs.writeText "${name}.yaml" (yaml.render case.attrs)}
        '')
        {
          secret = {
            attrs.api.encryption.key = yaml.secret "api_key";
            expected = ''
              api:
                encryption:
                  key: !secret api_key
            '';
          };
          ordered = {
            attrs.packages = yaml.ordered [
              {
                name = "b";
                value = yaml.include "/nix/store/x/b.yaml";
              }
              {
                name = "a";
                value = yaml.include "/nix/store/x/a.yaml";
              }
            ];
            expected = ''
              packages:
                b: !include /nix/store/x/b.yaml
                a: !include /nix/store/x/a.yaml
            '';
          };
          lambda = {
            attrs.x = [ (yaml.lambda "if (a) {\n  return 1;\n}") ];
            expected = ''
              x:
                - !lambda |-
                  if (a) {
                    return 1;
                  }
            '';
          };
          nested = {
            attrs.list = [
              {
                id = "a";
                "then" = [ { delay = "1s"; } ];
              }
              [ "b" ]
            ];
            expected = ''
              list:
                - id: "a"
                  then:
                    - delay: "1s"
                - - "b"
            '';
          };
          null-dropped = {
            attrs = {
              a = null;
              b = [
                null
                1
              ];
            };
            expected = ''
              b:
                - 1
            '';
          };
          quoted = {
            attrs = {
              v = "1.1.0";
              y = "y";
              e = { };
              l = [ ];
            };
            expected = ''
              e: {}
              l: []
              v: "1.1.0"
              "y": "y"
            '';
          };
          remove = {
            attrs.id = yaml.remove "external_media_player";
            expected = ''
              id: !remove external_media_player
            '';
          };
          extend = {
            attrs.id = yaml.extend "external_media_player";
            expected = ''
              id: !extend external_media_player
            '';
          };
        }
    )
    + "touch $out"
  );

  pre-roll = pkgs.runCommandCC "pre-roll-check" { } ''
    mkdir -p tree/esphome/components
    cp -r ${esphome.src}/esphome/components/voice_assistant tree/esphome/components/
    chmod -R u+w tree
    cd tree
    patch -p1 < ${../patches/0001-max-active-wake-words.patch}
    patch -p1 < ${../patches/0002-stt-pre-roll.patch}
    g++ -std=c++20 -Wall -Werror -I esphome/components/voice_assistant ${./pre_roll_test.cpp} -o pre_roll_test
    ./pre_roll_test
    touch $out
  '';

  golden = pkgs.runCommand "golden-check" { } ''
    diff -u ${./example.yaml} ${
      pkgs.writeText "example.yaml" (yaml.render (mkSatellite [ ./example.nix ]).config.esphomeConfig)
    }
    touch $out
  '';

  leds-defaults-lose =
    let
      leds =
        (mkSatellite [
          {
            leds.thinking = pkgs.lib.mapAttrs (_: pkgs.lib.mkDefault) {
              effect = "breathe";
              brightness = 0.2;
            };
            leds.waiting.color = pkgs.lib.mkDefault [
              1
              2
              3
            ];
          }
          ./example.nix
        ]).config.leds;
    in
    assert leds.thinking.effect == "twinkle" && leds.thinking.brightness == 1.0;
    assert
      leds.waiting.color == [
        1
        2
        3
      ];
    pkgs.runCommand "leds-defaults-lose" { } "touch $out";

  speaker-local-fails =
    assert
      !(builtins.tryEval
        (mkSatellite [
          ./example.nix
          { speaker = "local"; }
        ]).yaml.drvPath
      ).success;
    pkgs.runCommand "speaker-local-fails" { } "touch $out";

  stt-pre-roll-zero-omits = pkgs.runCommand "stt-pre-roll-zero-omits" { } ''
    if grep -q stt_pre_roll ${
      (mkSatellite [
        ./example.nix
        { sttPreRoll = 0.0; }
      ]).yaml
    }; then
      echo "stt_pre_roll rendered although sttPreRoll = 0" >&2
      exit 1
    fi
    touch $out
  '';
}
