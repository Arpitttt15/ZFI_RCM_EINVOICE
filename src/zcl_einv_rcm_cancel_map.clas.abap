CLASS zcl_einv_rcm_cancel_map DEFINITION
  PUBLIC
  FINAL
  CREATE PRIVATE.

  PUBLIC SECTION.

    CONSTANTS:
      gc_blocked   TYPE c LENGTH 1 VALUE 'B',
      gc_error     TYPE c LENGTH 1 VALUE 'E',
      gc_unknown   TYPE c LENGTH 1 VALUE 'U',
      gc_confirmed TYPE c LENGTH 1 VALUE 'S'.

    TYPES:
      BEGIN OF ty_result,
        outcome         TYPE c LENGTH 1,
        candidate_valid TYPE abap_bool,
        http_code       TYPE i,
        irn             TYPE string,
        cancel_date     TYPE string,
        error_code      TYPE string,
        message         TYPE string,
      END OF ty_result.

    CLASS-METHODS contract_verified
      IMPORTING
        iv_recovery        TYPE abap_bool DEFAULT abap_false
      RETURNING
        VALUE(rv_verified) TYPE abap_bool.

    CLASS-METHODS map_response
      IMPORTING
        im_expected_irn  TYPE string
        is_http          TYPE zcl_einv_rcm=>ty_http_result
        iv_recovery      TYPE abap_bool DEFAULT abap_false
      RETURNING
        VALUE(rs_result) TYPE ty_result.

  PROTECTED SECTION.

  PRIVATE SECTION.

    "Release only after authoritative provider contract verification.
    CONSTANTS:
      gc_new_cancel_contract TYPE abap_bool VALUE abap_true,
      gc_recovery_contract   TYPE abap_bool VALUE abap_false.

    TYPES:
      BEGIN OF ty_cancel_data,
        irn        TYPE string,
        canceldate TYPE string,
      END OF ty_cancel_data.

    TYPES:
      BEGIN OF ty_api_response,
        status       TYPE /ui2/cl_json=>json,
        data         TYPE /ui2/cl_json=>json,
        errordetails TYPE /ui2/cl_json=>json,
        detail       TYPE string,
        irn          TYPE /ui2/cl_json=>json,
        canceldate   TYPE /ui2/cl_json=>json,
      END OF ty_api_response.

    CLASS-METHODS is_timestamp_valid
      IMPORTING
        im_timestamp    TYPE string
      RETURNING
        VALUE(rv_valid) TYPE abap_bool.

ENDCLASS.



CLASS ZCL_EINV_RCM_CANCEL_MAP IMPLEMENTATION.


  METHOD contract_verified.

    rv_verified = COND #(
      WHEN iv_recovery = abap_true
      THEN gc_recovery_contract
      ELSE gc_new_cancel_contract
    ).

  ENDMETHOD.


  METHOD map_response.

    DATA:
      ls_response TYPE ty_api_response,
      ls_cancel   TYPE ty_cancel_data,
      lv_flat     TYPE abap_bool.

    CLEAR rs_result.

    "==================================================
    " STEP 01 - Default conservative outcome
    "==================================================

    rs_result-outcome   = gc_unknown.
    rs_result-http_code = is_http-http_code.

    rs_result-message =
      'Cancellation outcome unknown. Reconciliation required.'.

    "==================================================
    " STEP 02 - Validate expected IRN
    "==================================================

    IF strlen( im_expected_irn ) <> 64
       OR im_expected_irn CN '0123456789abcdefABCDEF'.

      rs_result-error_code = 'INVALID_EXPECTED_IRN'.

      rs_result-message =
        'Expected cancellation IRN is invalid.'.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 03 - Handle blocked execution
    "==================================================

    IF is_http-status = 'B'
       AND is_http-post_attempted = abap_false.

      rs_result-outcome = gc_blocked.

      rs_result-error_code = 'CANCEL_DISABLED'.

      rs_result-message =
        'Live cancellation is disabled.'.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 04 - Handle preparation failure
    "==================================================

    IF is_http-status = 'E'
       AND is_http-post_attempted = abap_false.

      rs_result-outcome = gc_error.

      rs_result-error_code = 'PREP_ERROR'.

      rs_result-message =
        'Cancellation request preparation failed.'.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 05 - Validate HTTP submission result
    "==================================================

    IF is_http-post_attempted <> abap_true.

      rs_result-error_code = 'NO_SUBMISSION'.

      rs_result-message =
        'No confirmed cancellation submission attempt.'.

      RETURN.

    ENDIF.

    IF is_http-status <> 'R'.

      rs_result-error_code = 'SUBMISSION_UNKNOWN'.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 06 - Validate HTTP response code
    "==================================================

    IF is_http-http_code = 0.

      rs_result-error_code = 'NO_RESPONSE'.

      RETURN.

    ENDIF.

    IF is_http-http_code = 401
       OR is_http-http_code = 403.

      rs_result-error_code = 'AUTHENTICATION'.

      rs_result-message =
        'Verify cancellation API authentication.'.

      RETURN.

    ENDIF.

    IF is_http-http_code >= 500.

      rs_result-error_code =
        |HTTP_{ is_http-http_code }|.

      RETURN.

    ENDIF.

    IF is_http-http_code < 200
       OR is_http-http_code >= 300.

      rs_result-error_code =
        |HTTP_{ is_http-http_code }|.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 07 - Validate response body
    "==================================================

    IF is_http-response_body IS INITIAL.

      rs_result-error_code = 'EMPTY_RESPONSE'.

      RETURN.

    ENDIF.

    DATA(lv_body_upper) =
      to_upper( is_http-response_body ).

    IF lv_body_upper CS '<HTML'
       OR lv_body_upper CS '<!DOCTYPE HTML'.

      rs_result-error_code = 'HTML_RESPONSE'.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 08 - Deserialize provider response
    "==================================================

    TRY.

        DATA(lo_json) = NEW /ui2/cl_json(
          strict_mode = abap_true
          name_mappings = VALUE #(
            ( abap = 'STATUS'       json = 'Status' )
            ( abap = 'DATA'         json = 'Data' )
            ( abap = 'ERRORDETAILS' json = 'ErrorDetails' )
            ( abap = 'DETAIL'       json = 'detail' )
            ( abap = 'IRN'          json = 'Irn' )
            ( abap = 'CANCELDATE'   json = 'CancelDate' )
          )
        ).

        "Accept only the observed two-field flat contract.
        "Both JSON property orders are supported.
        "Reject additional fields and duplicate properties.

        lv_flat = xsdbool(
          matches(
            val  = is_http-response_body
            pcre = `\s*\{\s*"Irn"\s*:\s*"[^"\\]*"\s*,`
                && `\s*"CancelDate"\s*:\s*"[^"\\]*"\s*\}\s*`
          )
          OR matches(
            val  = is_http-response_body
            pcre = `\s*\{\s*"CancelDate"\s*:\s*"[^"\\]*"\s*,`
                && `\s*"Irn"\s*:\s*"[^"\\]*"\s*\}\s*`
          )
        ).

        IF lv_flat = abap_true.

          "============================================
          " STEP 09A - Flat ExpoundTax response
          "============================================

          lo_json->deserialize_int(
            EXPORTING
              json = is_http-response_body
            CHANGING
              data = ls_cancel
          ).

        ELSE.

          "============================================
          " STEP 09B - Existing nested response
          "============================================

          lo_json->deserialize_int(
            EXPORTING
              json = is_http-response_body
            CHANGING
              data = ls_response
          ).

          "Reject mixed flat and nested response formats.

          IF ls_response-irn IS NOT INITIAL
             OR ls_response-canceldate IS NOT INITIAL.

            rs_result-error_code =
              'AMBIGUOUS_CANCEL_RESPONSE'.

            RETURN.

          ENDIF.

          IF ls_response-detail IS NOT INITIAL.

            rs_result-error_code = 'PROVIDER_DETAIL'.
            RETURN.

          ENDIF.

          IF ls_response-status <> '1'.

            rs_result-error_code =
              'PROVIDER_NOT_CONFIRMED'.

            RETURN.

          ENDIF.

          IF ls_response-errordetails <> 'null'.

            rs_result-error_code =
              'AMBIGUOUS_ERROR_DETAILS'.

            RETURN.

          ENDIF.

          IF ls_response-data IS INITIAL
             OR ls_response-data = 'null'.

            rs_result-error_code =
              'MISSING_CANCEL_DATA'.

            RETURN.

          ENDIF.

          "============================================
          " STEP 10 - Deserialize nested details
          "============================================

          lo_json->deserialize_int(
            EXPORTING
              json = ls_response-data
            CHANGING
              data = ls_cancel
          ).

        ENDIF.

      CATCH cx_root.

        rs_result-error_code = 'INVALID_JSON'.

        rs_result-message =
          'Cancellation response could not be interpreted.'.

        RETURN.

    ENDTRY.
    "==================================================
    " STEP 11 - Validate returned IRN
    "==================================================

    IF strlen( ls_cancel-irn ) <> 64
       OR ls_cancel-irn CN '0123456789abcdefABCDEF'.

      rs_result-error_code = 'INVALID_RETURNED_IRN'.

      RETURN.

    ENDIF.

    IF to_lower( ls_cancel-irn ) <>
       to_lower( im_expected_irn ).

      rs_result-error_code = 'IRN_MISMATCH'.

      rs_result-message =
        'Returned IRN does not match original IRN.'.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 12 - Validate cancellation timestamp
    "==================================================

    IF is_timestamp_valid(
         im_timestamp = ls_cancel-canceldate
       ) <> abap_true.

      rs_result-error_code = 'INVALID_CANCEL_DATE'.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 13 - Return validated cancellation candidate
    "
    " Flat ExpoundTax response observed in sandbox.
    " Nested and recovery responses remain unverified.
    "==================================================

    rs_result-candidate_valid = abap_true.
    rs_result-irn             = ls_cancel-irn.
    rs_result-cancel_date     = ls_cancel-canceldate.

    IF lv_flat = abap_true
       AND iv_recovery = abap_false
       AND is_http-post_attempted = abap_true
       AND is_http-http_code = 200
       AND contract_verified( iv_recovery ) = abap_true.

      rs_result-outcome = gc_confirmed.

      CLEAR rs_result-error_code.

      rs_result-message =
        'Authoritative cancellation response received.'.

      RETURN.

    ENDIF.

    rs_result-error_code = 'CONTRACT_UNVERIFIED'.

    rs_result-message =
      'Cancellation response candidate identified. '
      && 'Provider contract verification required.'.

    "Outcome remains UNKNOWN.

    "No database updates
    "No HTTP calls
    "No COMMIT or ROLLBACK
    "No automatic retries

  ENDMETHOD.


  METHOD is_timestamp_valid.

    rv_valid = abap_false.

    "==================================================
    " STEP 01 - Validate timestamp length
    "
    " Expected format: YYYY-MM-DD HH:MM:SS
    "==================================================

    IF strlen( im_timestamp ) <> 19.
      RETURN.
    ENDIF.

    "==================================================
    " STEP 02 - Validate timestamp separators
    "
    " Use STRING literal for blank separator.
    "==================================================

    IF im_timestamp+4(1)  <> '-'
       OR im_timestamp+7(1)  <> '-'
       OR im_timestamp+10(1) <> ` `
       OR im_timestamp+13(1) <> ':'
       OR im_timestamp+16(1) <> ':'.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 03 - Extract date and time components
    "==================================================

    DATA(lv_date_text) =
        im_timestamp+0(4)
      && im_timestamp+5(2)
      && im_timestamp+8(2).

    DATA(lv_time_text) =
        im_timestamp+11(2)
      && im_timestamp+14(2)
      && im_timestamp+17(2).

    IF lv_date_text CN '0123456789'
       OR lv_time_text CN '0123456789'.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 04 - Convert numeric components
    "==================================================

    DATA(lv_year) =
      CONV i( im_timestamp+0(4) ).

    DATA(lv_month) =
      CONV i( im_timestamp+5(2) ).

    DATA(lv_day) =
      CONV i( im_timestamp+8(2) ).

    DATA(lv_hour) =
      CONV i( im_timestamp+11(2) ).

    DATA(lv_minute) =
      CONV i( im_timestamp+14(2) ).

    DATA(lv_second) =
      CONV i( im_timestamp+17(2) ).

    "==================================================
    " STEP 05 - Validate basic calendar ranges
    "==================================================

    IF lv_year < 1
       OR lv_year > 9999
       OR lv_month < 1
       OR lv_month > 12
       OR lv_day < 1.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 06 - Determine maximum days in month
    "==================================================

    DATA lv_max_days TYPE i.

    CASE lv_month.

      WHEN 1 OR 3 OR 5 OR 7 OR 8 OR 10 OR 12.

        lv_max_days = 31.

      WHEN 4 OR 6 OR 9 OR 11.

        lv_max_days = 30.

      WHEN 2.

        lv_max_days = 28.

        "Leap year calculation

        DATA(lv_mod_4)   = lv_year MOD 4.
        DATA(lv_mod_100) = lv_year MOD 100.
        DATA(lv_mod_400) = lv_year MOD 400.

        IF lv_mod_400 = 0
           OR ( lv_mod_4 = 0
                AND lv_mod_100 <> 0 ).

          lv_max_days = 29.

        ENDIF.

    ENDCASE.

    IF lv_day > lv_max_days.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 07 - Validate time ranges
    "==================================================

    IF lv_hour > 23
       OR lv_minute > 59
       OR lv_second > 59.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 08 - Timestamp successfully validated
    "
    " No timezone conversion required.
    " Preserve original provider timestamp.
    "==================================================

    rv_valid = abap_true.

  ENDMETHOD.
ENDCLASS.
