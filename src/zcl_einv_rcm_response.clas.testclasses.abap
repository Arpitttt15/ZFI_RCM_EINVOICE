CLASS ltc_flat_provider_response DEFINITION
  FINAL
  FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.

  PRIVATE SECTION.

    CONSTANTS:
      gc_irn TYPE string VALUE
        '8dc54413e0bad79f05d7dde1a32200b6f635380ad8005031b56ce5cda5766720',
      gc_ackno TYPE string VALUE '122610118231523',
      gc_ackdt TYPE string VALUE '2026-12-09 19:18:01'.

    METHODS:
      get_flat_json
        RETURNING VALUE(rv_json) TYPE string,

      flat_success       FOR TESTING,
      nested_success     FOR TESTING,
      invalid_irn        FOR TESTING,
      invalid_ackno      FOR TESTING,
      null_signed_data   FOR TESTING,
      response_conflict  FOR TESTING,
      gst_rejection      FOR TESTING,
      http_timeout       FOR TESTING.

ENDCLASS.


CLASS ltc_flat_provider_response IMPLEMENTATION.

  METHOD get_flat_json.

    rv_json =
      `{"AckNo":` && gc_ackno &&
      `,"AckDt":"` && gc_ackdt &&
      `","Irn":"` && gc_irn &&
      `","SignedInvoice":"TEST_SIGNED_INVOICE"` &&
      `,"SignedQRCode":"TEST_SIGNED_QRCODE"` &&
      `,"Status":"ACT"` &&
      `,"EwbNo":null` &&
      `,"EwbDt":null` &&
      `,"EwbValidTill":null` &&
      `,"Remarks":null}`.

  ENDMETHOD.


  METHOD flat_success.

    DATA(ls_result) =
      zcl_einv_rcm_response=>parse_provider_response(
        im_http_code = 200
        im_response  = get_flat_json( )
      ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-outcome
      exp = 'S'
      msg = ls_result-message
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-http_code
      exp = 200
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-irn
      exp = gc_irn
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-ackno
      exp = gc_ackno
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-ackdt
      exp = gc_ackdt
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-irn_status
      exp = 'ACT'
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-signedinvoice
      exp = 'TEST_SIGNED_INVOICE'
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-signedqrcode
      exp = 'TEST_SIGNED_QRCODE'
    ).

    cl_abap_unit_assert=>assert_initial(
      act = ls_result-error_code
    ).

  ENDMETHOD.


  METHOD nested_success.

    DATA(lv_json) =
      `{"document_status":"SUCCESS",` &&
      `"govt_response":{"Success":"Y","Data":` &&
      get_flat_json( ) &&
      `}}`.

    DATA(ls_result) =
      zcl_einv_rcm_response=>parse_provider_response(
        im_http_code = 200
        im_response  = lv_json
      ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-outcome
      exp = 'S'
      msg = ls_result-message
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-irn
      exp = gc_irn
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-ackno
      exp = gc_ackno
    ).

  ENDMETHOD.


  METHOD invalid_irn.

    DATA(lv_json) = get_flat_json( ).

    REPLACE FIRST OCCURRENCE OF gc_irn
      IN lv_json WITH 'INVALID_IRN'.

    DATA(ls_result) =
      zcl_einv_rcm_response=>parse_provider_response(
        im_http_code = 200
        im_response  = lv_json
      ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-outcome
      exp = 'U'
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-error_code
      exp = 'INVALID_IRN'
    ).

    cl_abap_unit_assert=>assert_initial(
      act = ls_result-irn
    ).

  ENDMETHOD.


  METHOD invalid_ackno.

    DATA(lv_json) = get_flat_json( ).

    REPLACE FIRST OCCURRENCE OF gc_ackno
      IN lv_json WITH '12345'.

    DATA(ls_result) =
      zcl_einv_rcm_response=>parse_provider_response(
        im_http_code = 200
        im_response  = lv_json
      ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-outcome
      exp = 'U'
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-error_code
      exp = 'INVALID_ACKNO'
    ).

  ENDMETHOD.


  METHOD null_signed_data.

    DATA(lv_json) = get_flat_json( ).

    REPLACE FIRST OCCURRENCE OF
      `"TEST_SIGNED_INVOICE"`
      IN lv_json WITH `null`.

    DATA(ls_result) =
      zcl_einv_rcm_response=>parse_provider_response(
        im_http_code = 200
        im_response  = lv_json
      ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-outcome
      exp = 'U'
    ).

    cl_abap_unit_assert=>assert_initial(
      act = ls_result-irn
    ).

    "Repeat for missing signed QR code

    lv_json = get_flat_json( ).

    REPLACE FIRST OCCURRENCE OF
      `"TEST_SIGNED_QRCODE"`
      IN lv_json WITH `null`.

    ls_result =
      zcl_einv_rcm_response=>parse_provider_response(
        im_http_code = 200
        im_response  = lv_json
      ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-outcome
      exp = 'U'
    ).

    cl_abap_unit_assert=>assert_initial(
      act = ls_result-irn
    ).

  ENDMETHOD.


  METHOD response_conflict.

    DATA(lv_json) = get_flat_json( ).

    REPLACE FIRST OCCURRENCE OF
      `"Remarks":null`
      IN lv_json WITH
      `"Remarks":null,"ErrorDetails":[` &&
      `{"ErrorCode":"2174",` &&
      `"ErrorMessage":"Validation failed"}]`.

    DATA(ls_result) =
      zcl_einv_rcm_response=>parse_provider_response(
        im_http_code = 200
        im_response  = lv_json
      ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-outcome
      exp = 'U'
    ).

    cl_abap_unit_assert=>assert_initial(
      act = ls_result-irn
    ).

  ENDMETHOD.


  METHOD gst_rejection.

    DATA(lv_json) =
      `{"Status":0,` &&
      `"ErrorDetails":[` &&
      `{"ErrorCode":"2174",` &&
      `"ErrorMessage":"GST validation failed"}],` &&
      `"Data":null,"InfoDtls":null}`.

    DATA(ls_result) =
      zcl_einv_rcm_response=>parse_provider_response(
        im_http_code = 200
        im_response  = lv_json
      ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-outcome
      exp = 'E'
      msg = ls_result-message
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-error_code
      exp = '2174'
    ).

    cl_abap_unit_assert=>assert_initial(
      act = ls_result-irn
    ).

  ENDMETHOD.


  METHOD http_timeout.

    DATA(ls_result) =
      zcl_einv_rcm_response=>parse_provider_response(
        im_http_code = 504
        im_response  = `<html>504 Gateway Timeout</html>`
      ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-outcome
      exp = 'U'
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-error_code
      exp = 'HTTP_504'
    ).

    cl_abap_unit_assert=>assert_initial(
      act = ls_result-irn
    ).

  ENDMETHOD.

ENDCLASS.
