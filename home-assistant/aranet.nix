{
  services.home-assistant.extraComponents = [
    # The Aranet4 advertises only with "Smart Home integrations" on in its app.
    "aranet"
    # Not used, but without its library the discovery flow of a nearby device spams.
    "bthome"
  ];
}
