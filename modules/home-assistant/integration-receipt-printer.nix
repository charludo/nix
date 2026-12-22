{ lib, config, ... }:
let
  cfg = config.hass.receiptPrinter;
in
{
  options.hass.receiptPrinter = {
    host = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Address of an Epson receipt printer with ePOS-Print over plain HTTP (secure printing off)";
    };

    jinja = lib.mkOption {
      type = lib.types.str;
      readOnly = true;
      description = ''
        Jinja macros that build ePOS-Print XML for `script.quittung_drucken`:
        `q_text`, `q_small`, `q_heading`, `q_subheading`, `q_item(label, details)` (each ends its line), `q_span` (inline), `q_nl`, `q_cut`.
        Each element sets every style attribute, because the printer keeps styles across elements.
      '';
      default = ''
        {%- macro q_esc(s) -%}{{ (s | string).replace('&', '&amp;').replace('<', '&lt;').replace('>', '&gt;') }}{%- endmacro -%}
        {%- macro q_span(s, font='font_b', w=1, h=1, em=false, ul=false) -%}
          <text font="{{ font }}" width="{{ w }}" height="{{ h }}" em="{{ em | lower }}" ul="{{ ul | lower }}">{{ q_esc(s) }}</text>
        {%- endmacro -%}
        {%- macro q_nl(font='font_b') -%}<text font="{{ font }}" width="1" height="1">&#10;</text>{%- endmacro -%}
        {%- macro q_text(s) -%}{{ q_span(s) }}{{ q_nl() }}{%- endmacro -%}
        {%- macro q_small(s) -%}{{ q_span(s, font='font_c') }}{{ q_nl() }}{%- endmacro -%}
        {%- macro q_heading(s) -%}{{ q_span(s, font='font_a', h=2) }}{{ q_nl() }}{{ q_nl() }}{%- endmacro -%}
        {%- macro q_subheading(s) -%}{{ q_span(s, font='font_a', em=true) }}{{ q_nl() }}{%- endmacro -%}
        {%- macro q_item(label, details=[]) -%}
          {{ q_span(label) }}
          {%- if details %}{{ q_span(' (' ~ details | join(', ') ~ ')', font='font_c') }}{% endif -%}
          {{ q_nl(font='font_a') }}
        {%- endmacro -%}
        {%- macro q_cut() -%}<cut type="feed"/>{%- endmacro -%}
      '';
    };
  };

  config = lib.mkIf (cfg.host != null) {
    services.home-assistant.config.rest_command.quittung = {
      # Plain HTTP: the printer's TLS handshake alone takes 0.7–2.6 s.
      url = "http://${cfg.host}/cgi-bin/epos/service.cgi?devid=local_printer&timeout=10000";
      method = "POST";
      timeout = 20;
      content_type = "text/xml; charset=utf-8";
      headers.SOAPAction = "\"\"";
      payload = ''<?xml version="1.0" encoding="utf-8"?><s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/"><s:Body><epos-print xmlns="http://www.epson-pos.com/schemas/2011/03/epos-print">{{ xml }}</epos-print></s:Body></s:Envelope>'';
    };

    hass.scripts.quittung_drucken = {
      alias = "Quittung drucken";
      icon = "mdi:printer-pos";
      mode = "queued";
      fields.xml = {
        name = "ePOS-Print XML";
        required = true;
        selector.text.multiline = true;
      };
      sequence = [
        {
          action = "rest_command.quittung";
          data.xml = "{{ xml }}";
          response_variable = "antwort";
          continue_on_error = true;
        }
        {
          variables.ergebnis = {
            success = ''{{ antwort is defined and antwort.status == 200 and 'success="true"' in antwort.content }}'';
            code = ''{{ (antwort.content | regex_findall_index('code="([^"]*)"')) if antwort is defined and 'code="' in antwort.content else 'offline' }}'';
          };
        }
        {
          "if" = "{{ not ergebnis.success }}";
          "then" = [
            {
              action = "persistent_notification.create";
              data = {
                notification_id = "quittung_drucken";
                title = "Bondrucker";
                message = "Drucken fehlgeschlagen: {{ ergebnis.code or 'unbekannter Fehler' }}";
              };
            }
          ];
        }
        {
          stop = "";
          response_variable = "ergebnis";
        }
      ];
    };
  };
}
