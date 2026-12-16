
CLASS ltc_prod_success_map DEFINITION DEFERRED.

CLASS zcl_einv_rcm_result_map DEFINITION
  LOCAL FRIENDS ltc_prod_success_map.


CLASS ltc_prod_success_map DEFINITION FINAL
  FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.

  PRIVATE SECTION.

    CONSTANTS gc_irn TYPE string VALUE
      '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef'.

    DATA:
      ms_request  TYPE zi_einv_rcm_req,
      ms_response TYPE zcl_einv_rcm_response=>ty_result.


    METHODS setup.


    "==================================================
    " Existing five verified tests
    "==================================================

    METHODS:
      map_success          FOR TESTING,
      reject_invalid_irn   FOR TESTING,
      reject_missing_ack   FOR TESTING,
      reject_mock_response FOR TESTING,
      reject_simulation    FOR TESTING.


    "==================================================
    " New eight provider integration tests
    "==================================================

    METHODS:
      parse_success      FOR TESTING,
      map_full_response  FOR TESTING,
      parse_missing_ack  FOR TESTING,
      parse_failed_flag  FOR TESTING,
      parse_http_error   FOR TESTING,
      parse_invalid_json FOR TESTING,
      parse_mock_data    FOR TESTING,
      parse_conflict     FOR TESTING.


    "==================================================
    " Common test helper methods
    "==================================================

    METHODS make_response
      RETURNING
        VALUE(rv_json) TYPE string.


    METHODS assert_success_mapping
      IMPORTING
        is_mapping TYPE zcl_einv_rcm_result_map=>ty_mapping
        is_request TYPE zi_einv_rcm_req.


    METHODS assert_invalid_mapping
      IMPORTING
        is_mapping TYPE zcl_einv_rcm_result_map=>ty_mapping.


    METHODS assert_provider_failure
      IMPORTING
        im_response   TYPE string
        im_http_code  TYPE i DEFAULT 200
        im_expected   TYPE c DEFAULT 'U'
        im_error_code TYPE string OPTIONAL.

    METHODS map_flat_response FOR TESTING.

    METHODS:
      map_rr_vn_success       FOR TESTING,
      map_rr_vn_failure       FOR TESTING,
      reject_unsupported_type FOR TESTING,
      reject_rr_vn_mock       FOR TESTING.

ENDCLASS.




CLASS ltc_prod_success_map IMPLEMENTATION.


  METHOD setup.

    "==================================================
    " Synthetic in-memory test data only
    "
    " No database insertion
    " No actual HTTP request
    "==================================================

    ms_request = VALUE #(

      companycode        = '1000'
      accountingdocument = '5100000157'
      fiscalyear         = '2026'
      documenttype       = 'RE'
      businessplace      = '1027'
      recipientgstin     = '27AACCM1261A1Z3'
      selfinvoicenumber  = '5100000157100026'
      selfinvoicedate    = '20261030'
      processingmode     = 'P'
      requeststatus      = 'PROCESSING'
      attemptcount       = 1

    ).


    ms_response = VALUE #(

      outcome =
        zcl_einv_rcm_response=>gc_success

      irn = gc_irn

      ackno = '123456789012345'

      ackdt = '2026-12-02 15:30:00'

      irn_status = 'ACT'

      signedinvoice = 'UNIT_TEST_SIGNED_INVOICE'

      signedqrcode = 'UNIT_TEST_SIGNED_QR_CODE'

    ).

  ENDMETHOD.



  METHOD make_response.

    rv_json =

      `{"document_status":"SUCCESS",` &&

      `"govt_response":{"Success":"Y","Data":{` &&

      `"Irn":"` && gc_irn && `",` &&

      `"AckNo":123456789012345,` &&

      `"AckDt":"2026-12-02 15:30:00",` &&

      `"Status":"ACT",` &&

      `"SignedInvoice":"UNIT_TEST_SIGNED_INVOICE",` &&

      `"SignedQRCode":"UNIT_TEST_SIGNED_QR_CODE"` &&

      `}}}`.

  ENDMETHOD.



  METHOD assert_success_mapping.


    cl_abap_unit_assert=>assert_equals(
      act = is_mapping-valid
      exp = abap_true
      msg = is_mapping-message
    ).

    cl_abap_unit_assert=>assert_equals(
      act = is_mapping-outcome
      exp = 'S'
      msg = is_mapping-message
    ).


    cl_abap_unit_assert=>assert_equals(
      act = is_mapping-has_irn
      exp = abap_true
    ).

    cl_abap_unit_assert=>assert_equals(
      act = is_mapping-has_log
      exp = abap_true
    ).


    "Verify IRN document identification

    cl_abap_unit_assert=>assert_equals(
      act = is_mapping-irn_row-bukrs
      exp = is_request-companycode
    ).

    cl_abap_unit_assert=>assert_equals(
      act = is_mapping-irn_row-docno
      exp = is_request-accountingdocument
    ).

    cl_abap_unit_assert=>assert_equals(
      act = is_mapping-irn_row-doc_year
      exp = is_request-fiscalyear
    ).

    cl_abap_unit_assert=>assert_equals(
      act = is_mapping-irn_row-doc_type
      exp = is_request-documenttype
    ).

    cl_abap_unit_assert=>assert_equals(
      act = is_mapping-irn_row-bupla
      exp = is_request-businessplace
    ).

    cl_abap_unit_assert=>assert_equals(
      act = is_mapping-irn_row-odn
      exp = is_request-selfinvoicenumber
    ).

    cl_abap_unit_assert=>assert_equals(
      act = is_mapping-irn_row-odn_date
      exp = is_request-selfinvoicedate
    ).


    "Verify actual IRN response fields

    cl_abap_unit_assert=>assert_equals(
      act = CONV string( is_mapping-irn_row-irn )
      exp = ms_response-irn
    ).

    cl_abap_unit_assert=>assert_equals(
      act = CONV string( is_mapping-irn_row-ack_no )
      exp = ms_response-ackno
    ).

    cl_abap_unit_assert=>assert_equals(
      act = CONV string( is_mapping-irn_row-ack_date )
      exp = ms_response-ackdt
    ).

    cl_abap_unit_assert=>assert_equals(
      act = is_mapping-irn_row-irn_status
      exp = 'ACT'
    ).

    cl_abap_unit_assert=>assert_equals(
      act = CONV string( is_mapping-irn_row-signed_inv )
      exp = ms_response-signedinvoice
    ).

    cl_abap_unit_assert=>assert_equals(
      act = CONV string(
              is_mapping-irn_row-signed_qrcode )
      exp = ms_response-signedqrcode
    ).


    "Verify document processing log

    cl_abap_unit_assert=>assert_equals(
      act = is_mapping-log_row-docno
      exp = is_request-accountingdocument
    ).

    cl_abap_unit_assert=>assert_equals(
      act = is_mapping-log_row-method
      exp = 'GENERATE_IRN'
    ).

    cl_abap_unit_assert=>assert_equals(
      act = is_mapping-log_row-status
      exp = 'IRN Generated Successfully'
    ).

    cl_abap_unit_assert=>assert_equals(
  act = is_mapping-log_row-bukrs
  exp = is_request-companycode
).

    cl_abap_unit_assert=>assert_equals(
      act = is_mapping-log_row-doc_year
      exp = is_request-fiscalyear
    ).

    cl_abap_unit_assert=>assert_equals(
      act = is_mapping-log_row-doc_type
      exp = is_request-documenttype
    ).

  ENDMETHOD.



  METHOD assert_invalid_mapping.

    cl_abap_unit_assert=>assert_equals(
      act = is_mapping-valid
      exp = abap_false
    ).

    cl_abap_unit_assert=>assert_equals(
      act = is_mapping-has_irn
      exp = abap_false
    ).

    cl_abap_unit_assert=>assert_initial(
      act = is_mapping-irn_row
    ).

  ENDMETHOD.



  METHOD assert_provider_failure.

    "==================================================
    " Verify response parser
    "==================================================

    DATA(ls_result) =
      zcl_einv_rcm_response=>parse_provider_response(

        im_http_code = im_http_code

        im_response  = im_response

      ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_result-outcome
      exp = im_expected
      msg = |Parser: { ls_result-message }|
    ).


    IF im_error_code IS NOT INITIAL.

      cl_abap_unit_assert=>assert_equals(
        act = ls_result-error_code
        exp = im_error_code
      ).

    ENDIF.


    cl_abap_unit_assert=>assert_initial(
      act = ls_result-irn
    ).

    cl_abap_unit_assert=>assert_initial(
      act = ls_result-ackno
    ).

    cl_abap_unit_assert=>assert_initial(
      act = ls_result-signedinvoice
    ).

    cl_abap_unit_assert=>assert_initial(
      act = ls_result-signedqrcode
    ).


    "==================================================
    " Verify complete result mapping
    "==================================================

    DATA(ls_http) = VALUE zcl_einv_rcm=>ty_http_result(

      status         = 'R'
      post_attempted = abap_true
      http_code      = im_http_code
      response_body  = im_response

    ).


    DATA(ls_mapping) =
      zcl_einv_rcm_result_map=>map_provider_response(

        is_request = ms_request

        is_http    = ls_http

      ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_mapping-valid
      exp = abap_true
      msg = ls_mapping-message
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_mapping-outcome
      exp = im_expected
      msg = |Mapper: { ls_mapping-message }|
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_mapping-has_irn
      exp = abap_false
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_mapping-has_log
      exp = abap_true
    ).

    cl_abap_unit_assert=>assert_initial(
      act = ls_mapping-irn_row
    ).


    IF im_expected = 'E'.

      cl_abap_unit_assert=>assert_equals(
        act = ls_mapping-log_row-status
        exp = 'IRN Rejected'
      ).

    ELSE.

      cl_abap_unit_assert=>assert_equals(
        act = ls_mapping-log_row-status
        exp = 'IRN Outcome Unknown'
      ).

    ENDIF.


    IF im_error_code IS NOT INITIAL.

      cl_abap_unit_assert=>assert_equals(
        act = xsdbool(
          ls_mapping-log_row-message CS im_error_code
        )
        exp = abap_true
      ).

    ENDIF.

    cl_abap_unit_assert=>assert_equals(
  act = ls_mapping-log_row-bukrs
  exp = ms_request-companycode
).

    cl_abap_unit_assert=>assert_equals(
      act = ls_mapping-log_row-docno
      exp = ms_request-accountingdocument
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_mapping-log_row-doc_year
      exp = ms_request-fiscalyear
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_mapping-log_row-doc_type
      exp = ms_request-documenttype
    ).

  ENDMETHOD.



  "====================================================
  " TEST 01 - Existing successful result mapping
  "====================================================

  METHOD map_success.

    DATA(ls_mapping) =
      zcl_einv_rcm_result_map=>prepare_success_mapping(

        is_request  = ms_request

        is_response = ms_response

      ).

    assert_success_mapping(
      is_mapping = ls_mapping
      is_request = ms_request
    ).

  ENDMETHOD.



  "====================================================
  " TEST 02 - Existing invalid IRN protection
  "====================================================

  METHOD reject_invalid_irn.

    ms_response-irn = 'INVALID_IRN'.

    DATA(ls_mapping) =
      zcl_einv_rcm_result_map=>prepare_success_mapping(

        is_request  = ms_request

        is_response = ms_response

      ).

    assert_invalid_mapping(
      is_mapping = ls_mapping
    ).

  ENDMETHOD.



  "====================================================
  " TEST 03 - Existing acknowledgement validation
  "====================================================

  METHOD reject_missing_ack.

    CLEAR ms_response-ackno.

    DATA(ls_mapping) =
      zcl_einv_rcm_result_map=>prepare_success_mapping(

        is_request  = ms_request

        is_response = ms_response

      ).

    assert_invalid_mapping(
      is_mapping = ls_mapping
    ).

  ENDMETHOD.



  "====================================================
  " TEST 04 - Existing mock response protection
  "====================================================

  METHOD reject_mock_response.

    ms_response-signedinvoice =
      'MOCK_SIGNED_INVOICE'.

    DATA(ls_mapping) =
      zcl_einv_rcm_result_map=>prepare_success_mapping(

        is_request  = ms_request

        is_response = ms_response

      ).

    assert_invalid_mapping(
      is_mapping = ls_mapping
    ).

  ENDMETHOD.



  "====================================================
  " TEST 05 - Existing simulation mode protection
  "====================================================

  METHOD reject_simulation.

    ms_request-processingmode = 'T'.

    DATA(ls_mapping) =
      zcl_einv_rcm_result_map=>prepare_success_mapping(

        is_request  = ms_request

        is_response = ms_response

      ).

    assert_invalid_mapping(
      is_mapping = ls_mapping
    ).

  ENDMETHOD.



  "====================================================
  " TEST 06 - Parse successful provider response
  "====================================================

  METHOD parse_success.

    DATA(ls_result) =
      zcl_einv_rcm_response=>parse_provider_response(

        im_http_code = 200

        im_response  = make_response( )

      ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_result-outcome
      exp = zcl_einv_rcm_response=>gc_success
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
      exp = ms_response-ackno
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-ackdt
      exp = ms_response-ackdt
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-irn_status
      exp = 'ACT'
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-signedinvoice
      exp = ms_response-signedinvoice
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-signedqrcode
      exp = ms_response-signedqrcode
    ).

    cl_abap_unit_assert=>assert_initial(
      act = ls_result-error_code
    ).

  ENDMETHOD.



  "====================================================
  " TEST 07 - Complete response mapping
  "
  " Execute for both RCMDOM and RCMIMP document keys.
  "====================================================

  METHOD map_full_response.

    DATA(ls_request) = ms_request.


    DATA(ls_http) = VALUE zcl_einv_rcm=>ty_http_result(

      status         = 'R'

      post_attempted = abap_true

      http_code      = 200

      response_body  = make_response( )

    ).


    DO 2 TIMES.


      IF sy-index = 2.

        "RCMDOM test document

        ls_request-accountingdocument = '5100000040'.

        ls_request-selfinvoicenumber = '5100000040100026'.

        ls_request-selfinvoicedate = '20260504'.

      ENDIF.


      DATA(ls_mapping) =
        zcl_einv_rcm_result_map=>map_provider_response(

          is_request = ls_request

          is_http    = ls_http

        ).


      assert_success_mapping(
        is_mapping = ls_mapping
        is_request = ls_request
      ).


    ENDDO.

  ENDMETHOD.



  "====================================================
  " TEST 08 - Missing or invalid acknowledgement
  "====================================================

  METHOD parse_missing_ack.

    DATA(lv_json) = make_response( ).


    "Missing acknowledgement number

    REPLACE FIRST OCCURRENCE OF
      `"AckNo":123456789012345,`
      IN lv_json
      WITH ``.


    assert_provider_failure(
      im_response   = lv_json
      im_error_code = 'INVALID_ACKNO'
    ).


    "Invalid acknowledgement date

    lv_json = make_response( ).

    REPLACE FIRST OCCURRENCE OF
      '2026-12-02 15:30:00'
      IN lv_json
      WITH '2026-02-30 15:30:00'.


    assert_provider_failure(
      im_response   = lv_json
      im_error_code = 'INVALID_ACKDT'
    ).

  ENDMETHOD.



  "====================================================
  " TEST 09 - Failed success flag and GST rejection
  "====================================================

  METHOD parse_failed_flag.

    DATA(lv_json) = make_response( ).


    REPLACE FIRST OCCURRENCE OF
      `"Success":"Y"`
      IN lv_json
      WITH `"Success":"N"`.


    assert_provider_failure(
      im_response   = lv_json
      im_error_code = 'SUCCESS_NOT_CONFIRMED'
    ).


    "Existing confirmed GST validation rejection

    lv_json =
      `{"Status":0,"ErrorDetails":[{` &&
      `"ErrorCode":"2211",` &&
      `"ErrorMessage":"Supplier and recipient GSTIN ` &&
      `should not be the same."}],` &&
      `"Data":null,"InfoDtls":null}`.


    assert_provider_failure(
      im_response   = lv_json
      im_expected   = 'E'
      im_error_code = '2211'
    ).


    "Unclassified application error

    lv_json =
      `{"Status":0,"ErrorDetails":[{` &&
      `"ErrorCode":"5002",` &&
      `"ErrorMessage":"Application error"}],` &&
      `"Data":null,"InfoDtls":null}`.


    assert_provider_failure(
      im_response   = lv_json
      im_expected   = 'U'
      im_error_code = '5002'
    ).

  ENDMETHOD.



  "====================================================
  " TEST 10 - HTTP and connection failures
  "====================================================

  METHOD parse_http_error.

    assert_provider_failure(
      im_response   = make_response( )
      im_http_code  = 504
      im_error_code = 'HTTP_504'
    ).


    assert_provider_failure(
      im_response   = make_response( )
      im_http_code  = 401
      im_error_code = 'AUTHENTICATION'
    ).


    assert_provider_failure(
      im_response   = ``
      im_http_code  = 0
      im_error_code = 'NO_RESPONSE'
    ).


    "Submission attempted but response outcome unknown

    DATA(ls_mapping) =
      zcl_einv_rcm_result_map=>map_provider_response(

        is_request = ms_request

        is_http = VALUE #(

          status         = 'U'
          post_attempted = abap_true

        )

      ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_mapping-valid
      exp = abap_true
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_mapping-outcome
      exp = 'U'
    ).

    cl_abap_unit_assert=>assert_initial(
      act = ls_mapping-irn_row
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_mapping-has_irn
      exp = abap_false
    ).

  ENDMETHOD.



  "====================================================
  " TEST 11 - Invalid response content
  "====================================================

  METHOD parse_invalid_json.

    "HTML gateway response

    assert_provider_failure(
      im_response   = `<html>Bad Gateway</html>`
      im_error_code = 'HTML_RESPONSE'
    ).


    "Malformed JSON

    assert_provider_failure(
      im_response = `{"document_status":`
    ).


    "Invalid IRN in otherwise successful response

    DATA(lv_json) = make_response( ).


    REPLACE FIRST OCCURRENCE OF
      gc_irn
      IN lv_json
      WITH 'INVALID_IRN'.


    assert_provider_failure(
      im_response   = lv_json
      im_error_code = 'INVALID_IRN'
    ).


    "Inactive IRN status

    lv_json = make_response( ).


    REPLACE FIRST OCCURRENCE OF
      `"Status":"ACT"`
      IN lv_json
      WITH `"Status":"CAN"`.


    assert_provider_failure(
      im_response   = lv_json
      im_error_code = 'INVALID_IRN_STATUS'
    ).

  ENDMETHOD.



  "====================================================
  " TEST 12 - Mock and missing signed data
  "====================================================

  METHOD parse_mock_data.

    DATA(lv_json) = make_response( ).


    REPLACE FIRST OCCURRENCE OF
      'UNIT_TEST_SIGNED_INVOICE'
      IN lv_json
      WITH 'MOCK_SIGNED_INVOICE'.


    assert_provider_failure(
      im_response   = lv_json
      im_error_code = 'MOCK_RESPONSE'
    ).


    "Missing signed QR code

    lv_json = make_response( ).


    REPLACE FIRST OCCURRENCE OF
      'UNIT_TEST_SIGNED_QR_CODE'
      IN lv_json
      WITH ``.


    assert_provider_failure(
      im_response   = lv_json
      im_error_code = 'MISSING_SIGNED_DATA'
    ).

  ENDMETHOD.



  "====================================================
  " TEST 13 - Conflicting response information
  "====================================================

  METHOD parse_conflict.

    DATA(lv_json) = make_response( ).


    "Root-level error alongside success

    REPLACE FIRST OCCURRENCE OF
      `"document_status":"SUCCESS",`
      IN lv_json
      WITH
        `"document_status":"SUCCESS",` &&
        `"error_response":{"message":"Rejected"},`.


    assert_provider_failure(
      im_response   = lv_json
      im_error_code = 'RESPONSE_CONFLICT'
    ).


    "Nested government response error

    lv_json = make_response( ).


    REPLACE FIRST OCCURRENCE OF
      `"Success":"Y",`
      IN lv_json
      WITH
        `"Success":"Y",` &&
        `"error_response":{"message":"Rejected"},`.


    assert_provider_failure(
      im_response   = lv_json
      im_error_code = 'RESPONSE_CONFLICT'
    ).


    "Alternate unverified response format

    assert_provider_failure(
      im_response =
        `{"Status":1,"Data":{"Irn":"UNVERIFIED"}}`
      im_error_code = 'UNVERIFIED_RESPONSE'
    ).

  ENDMETHOD.

  METHOD map_flat_response.

    ms_request-accountingdocument = '5100000165'.
    ms_request-selfinvoicenumber  = '5100000165100026'.
    ms_request-selfinvoicedate    = '20261209'.

    ms_response-irn =
      '8dc54413e0bad79f05d7dde1a32200b6f635380ad8005031b56ce5cda5766720'.

    ms_response-ackno = '122610118231523'.
    ms_response-ackdt = '2026-12-09 19:18:01'.

    "Synthetic long payloads for truncation testing

    ms_response-signedinvoice =
      repeat( val = 'A1b2C3d4' occ = 375 ).

    ms_response-signedqrcode =
      repeat( val = 'X1y2Z3w4' occ = 125 ).

    DATA(lv_json) =
      `{"AckNo":` && ms_response-ackno &&
      `,"AckDt":"` && ms_response-ackdt &&
      `","Irn":"` && ms_response-irn &&
      `","SignedInvoice":"` &&
        ms_response-signedinvoice &&
      `","SignedQRCode":"` &&
        ms_response-signedqrcode &&
      `","Status":"ACT"` &&
      `,"EwbNo":null` &&
      `,"EwbDt":null` &&
      `,"EwbValidTill":null` &&
      `,"Remarks":null}`.

    DATA(ls_http) = VALUE zcl_einv_rcm=>ty_http_result(
      status         = 'R'
      post_attempted = abap_true
      http_code      = 200
      response_body  = lv_json
    ).

    DATA(ls_mapping) =
      zcl_einv_rcm_result_map=>map_provider_response(
        is_request = ms_request
        is_http    = ls_http
      ).

    assert_success_mapping(
      is_mapping = ls_mapping
      is_request = ms_request
    ).

  ENDMETHOD.

    "====================================================
  " TEST 15 - RR/VN successful provider response
  " Validate wrapped and flat response formats
  "====================================================

  METHOD map_rr_vn_success.

    DATA(lv_flat_json) =
      `{"AckNo":` && ms_response-ackno &&
      `,"AckDt":"` && ms_response-ackdt &&
      `","Irn":"` && ms_response-irn &&
      `","SignedInvoice":"` &&
        ms_response-signedinvoice &&
      `","SignedQRCode":"` &&
        ms_response-signedqrcode &&
      `","Status":"ACT"` &&
      `,"EwbNo":null` &&
      `,"EwbDt":null` &&
      `,"EwbValidTill":null` &&
      `,"Remarks":null}`.

    DO 2 TIMES.

      DATA(ls_request) = ms_request.

      IF sy-index = 1.

        ls_request-documenttype       = 'RR'.
        ls_request-accountingdocument = '9999999998'.
        ls_request-selfinvoicenumber  = '9999999998100026'.

      ELSE.

        ls_request-documenttype       = 'VN'.
        ls_request-accountingdocument = '9999999999'.
        ls_request-selfinvoicenumber  = '9999999999100026'.

      ENDIF.

      DATA(ls_http) = VALUE zcl_einv_rcm=>ty_http_result(
        status         = 'R'
        post_attempted = abap_true
        http_code      = 200
        response_body  = make_response( )
      ).

      "Wrapped provider response

      DATA(ls_mapping) =
        zcl_einv_rcm_result_map=>map_provider_response(
          is_request = ls_request
          is_http    = ls_http
        ).

      assert_success_mapping(
        is_mapping = ls_mapping
        is_request = ls_request
      ).

      "Flat provider response

      ls_http-response_body = lv_flat_json.

      ls_mapping =
        zcl_einv_rcm_result_map=>map_provider_response(
          is_request = ls_request
          is_http    = ls_http
        ).

      assert_success_mapping(
        is_mapping = ls_mapping
        is_request = ls_request
      ).

    ENDDO.

  ENDMETHOD.


  "====================================================
  " TEST 16 - RR/VN rejection and unknown outcomes
  "====================================================

  METHOD map_rr_vn_failure.

    DO 2 TIMES.

      ms_request-documenttype = COND #(
        WHEN sy-index = 1 THEN 'RR'
        ELSE 'VN'
      ).

      "Confirmed business rejection

      assert_provider_failure(
        im_response =
          `{"Status":0,"ErrorDetails":[{` &&
          `"ErrorCode":"2211",` &&
          `"ErrorMessage":"Supplier and recipient GSTIN ` &&
          `should not be the same."}],` &&
          `"Data":null,"InfoDtls":null}`

        im_expected   = 'E'
        im_error_code = '2211'
      ).

      "Uncertain HTTP outcome

      assert_provider_failure(
        im_response   = make_response( )
        im_http_code  = 504
        im_expected   = 'U'
        im_error_code = 'HTTP_504'
      ).

      "Submission attempted but outcome unknown

      DATA(ls_mapping) =
        zcl_einv_rcm_result_map=>map_provider_response(
          is_request = ms_request
          is_http    = VALUE #(
            status         = 'U'
            post_attempted = abap_true
          )
        ).

      cl_abap_unit_assert=>assert_equals(
        act = ls_mapping-valid
        exp = abap_true
      ).

      cl_abap_unit_assert=>assert_equals(
        act = ls_mapping-outcome
        exp = 'U'
      ).

      cl_abap_unit_assert=>assert_equals(
        act = ls_mapping-has_irn
        exp = abap_false
      ).

      cl_abap_unit_assert=>assert_initial(
        act = ls_mapping-irn_row
      ).

      cl_abap_unit_assert=>assert_equals(
        act = ls_mapping-has_log
        exp = abap_true
      ).

      cl_abap_unit_assert=>assert_equals(
        act = ls_mapping-log_row-doc_type
        exp = ms_request-documenttype
      ).

      cl_abap_unit_assert=>assert_equals(
        act = ls_mapping-log_row-status
        exp = 'IRN Outcome Unknown'
      ).

      cl_abap_unit_assert=>assert_equals(
        act = xsdbool(
          ls_mapping-message CS 'SUBMISSION_UNKNOWN'
        )
        exp = abap_true
      ).

    ENDDO.

  ENDMETHOD.


  "====================================================
  " TEST 17 - Unsupported productive document types
  "====================================================

  METHOD reject_unsupported_type.

    DO 2 TIMES.

      DATA(ls_request) = ms_request.

      IF sy-index = 1.
        ls_request-documenttype = 'SA'.
      ELSE.
        CLEAR ls_request-documenttype.
      ENDIF.

      "Validate direct success mapping protection

      DATA(ls_mapping) =
        zcl_einv_rcm_result_map=>prepare_success_mapping(
          is_request  = ls_request
          is_response = ms_response
        ).

      assert_invalid_mapping(
        is_mapping = ls_mapping
      ).

      cl_abap_unit_assert=>assert_equals(
        act = ls_mapping-message
        exp = 'Incomplete productive request identity.'
      ).

      cl_abap_unit_assert=>assert_initial(
        act = ls_mapping-log_row
      ).

      "Validate complete provider mapping protection

      ls_mapping =
        zcl_einv_rcm_result_map=>map_provider_response(
          is_request = ls_request
          is_http    = VALUE #(
            status         = 'R'
            post_attempted = abap_true
            http_code      = 200
            response_body  = make_response( )
          )
        ).

      assert_invalid_mapping(
        is_mapping = ls_mapping
      ).

      cl_abap_unit_assert=>assert_equals(
        act = ls_mapping-message
        exp = 'Incomplete productive request identity.'
      ).

      cl_abap_unit_assert=>assert_equals(
        act = ls_mapping-has_log
        exp = abap_false
      ).

      cl_abap_unit_assert=>assert_initial(
        act = ls_mapping-log_row
      ).

    ENDDO.

  ENDMETHOD.


  "====================================================
  " TEST 18 - Preserve RE-only mock simulation policy
  "====================================================

  METHOD reject_rr_vn_mock.

    DATA(ls_request) = ms_request.

    ls_request-companycode        = '1000'.
    ls_request-accountingdocument = '5100000040'.
    ls_request-fiscalyear         = '2026'.
    ls_request-selfinvoicenumber  = '5100000040100026'.
    ls_request-selfinvoicedate    = '20260504'.
    ls_request-processingmode     = 'T'.
    ls_request-requeststatus      = 'SIMULATED'.
    ls_request-attemptcount       = 0.

    DO 2 TIMES.

      ls_request-documenttype = COND #(
        WHEN sy-index = 1 THEN 'RR'
        ELSE 'VN'
      ).

      DATA(ls_mapping) =
        zcl_einv_rcm_result_map=>map_mock_response(
          is_request   = ls_request
          im_http_code = 200
          im_response  = make_response( )
        ).

      assert_invalid_mapping(
        is_mapping = ls_mapping
      ).

      cl_abap_unit_assert=>assert_equals(
        act = ls_mapping-message
        exp = 'Document is not permitted for simulation.'
      ).

      cl_abap_unit_assert=>assert_equals(
        act = ls_mapping-has_log
        exp = abap_false
      ).

      cl_abap_unit_assert=>assert_initial(
        act = ls_mapping-log_row
      ).

    ENDDO.

  ENDMETHOD.
ENDCLASS.

