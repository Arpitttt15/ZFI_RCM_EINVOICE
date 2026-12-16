CLASS zcl_einv_rcm_http_poc DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.

    INTERFACES if_http_service_extension.

  PROTECTED SECTION.
  PRIVATE SECTION.

ENDCLASS.



CLASS ZCL_EINV_RCM_HTTP_POC IMPLEMENTATION.


  METHOD if_http_service_extension~handle_request.

  "Obsolete HTTP POC permanently disabled.
  "RCM processing is permitted only through RAP actions.

  response->set_header_field(
    i_name  = 'Content-Type'
    i_value = 'application/json'
  ).

  response->set_header_field(
    i_name  = 'Cache-Control'
    i_value = 'no-store'
  ).

  response->set_status(
    i_code   = 403
    i_reason = 'Forbidden'
  ).

  response->set_text(
    `{"status":"BLOCKED",` &&
    `"message":"Standalone RCM HTTP POC is disabled."}`
  ).

ENDMETHOD.
ENDCLASS.
