{ lib, ... }:
{
  options.hass.speakers = lib.mkOption {
    default = [ ];
    description = "The Sonos speakers, one per room";
    type = lib.types.listOf (
      lib.types.submodule {
        options = {
          name = lib.mkOption {
            type = lib.types.str;
            description = "Room name as spoken";
          };
          sonos = lib.mkOption {
            type = lib.types.str;
            description = "The Sonos media_player entity_id";
          };
          player = lib.mkOption {
            type = lib.types.str;
            description = "The Music Assistant media_player entity_id of the same speaker";
          };
        };
      }
    );
  };
}
