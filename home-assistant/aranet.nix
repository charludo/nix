{
  services.home-assistant.extraComponents = [
    # Core integration over BLE; the Aranet4 needs "Smart Home integrations"
    # enabled in the Aranet app to advertise its readings.
    "aranet"
    # Not used: a BTHome device nearby gets discovered, and the discovery
    # flow raises every few seconds without the integration's library.
    "bthome"
  ];
}
