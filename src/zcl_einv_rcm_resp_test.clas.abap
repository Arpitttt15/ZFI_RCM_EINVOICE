
CLASS zcl_einv_rcm_resp_test DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.

    INTERFACES if_oo_adt_classrun.

  PRIVATE SECTION.

    CONSTANTS:

      gc_success TYPE c LENGTH 1 VALUE 'S',
      gc_error   TYPE c LENGTH 1 VALUE 'E',
      gc_unknown TYPE c LENGTH 1 VALUE 'U'.


    "==================================================
    " Reuse result type from global response class
    "==================================================

    TYPES ty_result TYPE zcl_einv_rcm_response=>ty_result.


    "==================================================
    " Mock test case structure
    "==================================================

    TYPES:

      BEGIN OF ty_test_case,

        test_name TYPE string,
        http_code TYPE i,
        response  TYPE string,
        expected  TYPE c LENGTH 1,

      END OF ty_test_case,

      ty_test_cases TYPE STANDARD TABLE OF ty_test_case
        WITH EMPTY KEY.


    "==================================================
    " Delegate response parsing to reusable class
    "==================================================

    METHODS parse_mock_response

      IMPORTING
        im_http_code TYPE i
        im_response  TYPE string

      RETURNING
        VALUE(rs_result) TYPE ty_result.


ENDCLASS.



CLASS ZCL_EINV_RCM_RESP_TEST IMPLEMENTATION.


  METHOD parse_mock_response.


    "==================================================
    " Centralized response processing
    " No HTTP execution or database modification
    "==================================================

    rs_result =
      zcl_einv_rcm_response=>parse_mock_response(
        im_http_code = im_http_code
        im_response  = im_response
      ).


  ENDMETHOD.


  METHOD if_oo_adt_classrun~main.


    CONSTANTS:

      lc_separator TYPE string
        VALUE '==================================================',

      lc_mock_irn TYPE string
        VALUE
        '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',

      lc_mock_ackno TYPE string
        VALUE '123456789012345',

      lc_mock_ackdt TYPE string
        VALUE '2026-12-01 15:30:00',

      lc_mock_signed_inv TYPE string
        VALUE 'MOCK_SIGNED_INVOICE',

      lc_mock_signed_qr TYPE string
        VALUE 'MOCK_SIGNED_QR_CODE'.


    DATA:

      lt_cases        TYPE ty_test_cases,
      lv_passed       TYPE i,
      lv_failed       TYPE i,
      lv_case_success TYPE abap_bool.


    out->write( lc_separator ).

    out->write(
      'RCM E-INVOICE - MOCK API RESPONSE TEST'
    ).

    out->write(
      'REUSABLE RESPONSE PROCESSING CLASS'
    ).

    out->write(
      'SIMULATION ONLY - NO ACTUAL API CALL'
    ).

    out->write( lc_separator ).


    "==================================================
    " TEST CASE 01 - Successful mock IRN response
    "==================================================

    DATA(lv_success_json) =

      `{"document_status":"SUCCESS",` &&

      `"govt_response":{"Success":"Y","Data":{` &&

      `"Irn":"` && lc_mock_irn && `",` &&

      `"AckNo":` && lc_mock_ackno && `,` &&

      `"AckDt":"` && lc_mock_ackdt && `",` &&

      `"Status":"ACT",` &&

      `"SignedInvoice":"` && lc_mock_signed_inv && `",` &&

      `"SignedQRCode":"` && lc_mock_signed_qr && `"` &&

      `}}}`.


    APPEND VALUE #(

      test_name = '01 - Successful IRN response'
      http_code = 200
      response  = lv_success_json
      expected  = gc_success

    ) TO lt_cases.


    "==================================================
    " TEST CASE 02 - GST validation rejection
    "==================================================

    APPEND VALUE #(

      test_name = '02 - GST validation rejection'
      http_code = 200

      response =

        `{"document_status":"FAILED",` &&

        `"govt_response":{"Success":"N"},` &&

        `"error_response":{` &&

        `"code":"VALIDATION_ERROR",` &&

        `"message":"Mock GST validation rejection"` &&

        `}}`

      expected = gc_error

    ) TO lt_cases.


    "==================================================
    " TEST CASE 03 - Duplicate IRN
    "==================================================

    APPEND VALUE #(

      test_name = '03 - Duplicate IRN'
      http_code = 200

      response =

        `{"document_status":"FAILED",` &&

        `"govt_response":{"Success":"N"},` &&

        `"error_response":{` &&

        `"code":"DUPLICATE_IRN",` &&

        `"message":"Mock duplicate IRN response"` &&

        `}}`

      expected = gc_unknown

    ) TO lt_cases.


    "==================================================
    " TEST CASE 04 - Incomplete success response
    "==================================================

    APPEND VALUE #(

      test_name = '04 - Incomplete success response'
      http_code = 200

      response =

        `{"document_status":"SUCCESS",` &&

        `"govt_response":{"Success":"Y","Data":{` &&

        `"Irn":"` && lc_mock_irn && `",` &&

        `"Status":"ACT"` &&

        `}}}`

      expected = gc_unknown

    ) TO lt_cases.


    "==================================================
    " TEST CASE 05 - Invalid JSON response
    "==================================================

    APPEND VALUE #(

      test_name = '05 - Invalid JSON response'
      http_code = 200
      response  = 'INVALID_RESPONSE'
      expected  = gc_unknown

    ) TO lt_cases.


    "==================================================
    " TEST CASE 06 - Service unavailable
    "==================================================

    APPEND VALUE #(

      test_name = '06 - HTTP 503 service unavailable'
      http_code = 503
      response  = ''
      expected  = gc_unknown

    ) TO lt_cases.


    "==================================================
    " TEST CASE 07 - Connection timeout
    "==================================================

    APPEND VALUE #(

      test_name = '07 - Connection timeout'
      http_code = 0
      response  = ''
      expected  = gc_unknown

    ) TO lt_cases.


    "==================================================
    " Execute all mock test cases
    "==================================================

    LOOP AT lt_cases INTO DATA(ls_case).


      out->write( lc_separator ).

      out->write( ls_case-test_name ).


      "------------------------------------------------
      " Execute reusable response parser
      "------------------------------------------------

      DATA(ls_result) = parse_mock_response(

        im_http_code = ls_case-http_code
        im_response  = ls_case-response

      ).


      "------------------------------------------------
      " Display response processing result
      "------------------------------------------------

      out->write(
        |HTTP Code : { ls_result-http_code }|
      ).

      out->write(
        |Expected  : { ls_case-expected }|
      ).

      out->write(
        |Actual    : { ls_result-outcome }|
      ).

      out->write(
        |Message   : { ls_result-message }|
      ).


      "------------------------------------------------
      " Verify common response fields
      "------------------------------------------------

      lv_case_success = xsdbool(

        ls_result-outcome = ls_case-expected

        AND ls_result-http_code = ls_case-http_code

        AND ls_result-message IS NOT INITIAL

      ).


      "------------------------------------------------
      " Verify complete successful response
      "------------------------------------------------

      IF ls_case-expected = gc_success.


        IF ls_result-irn <> lc_mock_irn

           OR ls_result-ackno <> lc_mock_ackno

           OR ls_result-ackdt <> lc_mock_ackdt

           OR ls_result-irn_status <> 'ACT'

           OR ls_result-signedinvoice <>
              lc_mock_signed_inv

           OR ls_result-signedqrcode <>
              lc_mock_signed_qr

           OR ls_result-error_code IS NOT INITIAL.


          lv_case_success = abap_false.


        ENDIF.


        out->write(
          |IRN Length     : { strlen( ls_result-irn ) }|
        ).

        out->write(
          |Ack No         : { ls_result-ackno }|
        ).

        out->write(
          |Ack Date       : { ls_result-ackdt }|
        ).

        out->write(
          |IRN Status     : { ls_result-irn_status }|
        ).

        out->write(
          |Signed Invoice : { ls_result-signedinvoice }|
        ).

        out->write(
          |Signed QR Code : { ls_result-signedqrcode }|
        ).


      ENDIF.


      "------------------------------------------------
      " Verify GST rejection response
      "------------------------------------------------

      IF ls_case-expected = gc_error.


        IF ls_result-irn IS NOT INITIAL

           OR ls_result-ackno IS NOT INITIAL

           OR ls_result-error_code <>
              'VALIDATION_ERROR'.

          lv_case_success = abap_false.

        ENDIF.


      ENDIF.


      "------------------------------------------------
      " Verify duplicate IRN response classification
      "------------------------------------------------

      IF ls_case-test_name = '03 - Duplicate IRN'.


        IF ls_result-error_code <> 'DUPLICATE_IRN'

           OR ls_result-outcome <> gc_unknown.

          lv_case_success = abap_false.

        ENDIF.


      ENDIF.


      "------------------------------------------------
      " Display error code when available
      "------------------------------------------------

      IF ls_result-error_code IS NOT INITIAL.

        out->write(
          |Error Code: { ls_result-error_code }|
        ).

      ENDIF.


      "------------------------------------------------
      " Test result
      "------------------------------------------------

      IF lv_case_success = abap_true.

        lv_passed = lv_passed + 1.

        out->write(
          'TEST RESULT: PASSED'
        ).

      ELSE.

        lv_failed = lv_failed + 1.

        out->write(
          'TEST RESULT: FAILED'
        ).

      ENDIF.


    ENDLOOP.


    "==================================================
    " Final test summary
    "==================================================

    out->write( lc_separator ).

    out->write(
      'FINAL TEST SUMMARY'
    ).

    out->write(
      |Total Tests  : { lines( lt_cases ) }|
    ).

    out->write(
      |Passed Tests : { lv_passed }|
    ).

    out->write(
      |Failed Tests : { lv_failed }|
    ).


    IF lv_failed = 0.

      out->write(
        'FINAL TEST RESULT: SUCCESS'
      ).

    ELSE.

      out->write(
        'FINAL TEST RESULT: FAILED'
      ).

    ENDIF.


    out->write( lc_separator ).

    out->write(
      'Response Parser: ZCL_EINV_RCM_RESPONSE'
    ).

    out->write(
      'No actual HTTP request executed.'
    ).

    out->write(
      'No actual IRN generated.'
    ).

    out->write(
      'No database records inserted or updated.'
    ).

    out->write( lc_separator ).


  ENDMETHOD.
ENDCLASS.
