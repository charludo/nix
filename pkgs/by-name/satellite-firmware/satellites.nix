{ lib, pkgs, ... }:
{
  defaults = lib.mapAttrsRecursive (_: lib.mkDefault) {
    board = "xvf3800";
    wakeWords = lib.mapAttrs (id: m: {
      inherit (m) phrase name;
      manifest = "${pkgs.ours.wohnzimmer-wake-words}/${id}.json";
    }) pkgs.ours.wohnzimmer-wake-words.models;
    leds =
      let
        color = [
          128
          171
          255
        ];
      in
      {
        waiting = {
          inherit color;
          effect = "led_beam";
          brightness = 0.8;
        };
        listening = {
          inherit color;
          effect = "led_beam";
          brightness = 1.0;
        };
        thinking = {
          inherit color;
          effect = "twinkle";
          brightness = 0.8;
        };
        replying = {
          inherit color;
          effect = "twinkle";
          speed = 1.5;
          brightness = 1.0;
        };
      };
  };

  satellites = {
    buero.wifi.address = "192.168.24.209";
    kueche.wifi.address = "192.168.24.210";
    schlafzimmer.wifi.address = "192.168.24.212";
  };
}
