
CLASS zcl_einv_rcm_response DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.

    CONSTANTS:
      gc_success TYPE c LENGTH 1 VALUE 'S',
      gc_error   TYPE c LENGTH 1 VALUE 'E',
      gc_unknown TYPE c LENGTH 1 VALUE 'U'.


    TYPES:

      BEGIN OF ty_result,

        outcome       TYPE c LENGTH 1,
        message       TYPE string,
        http_code     TYPE i,
        irn           TYPE string,
        ackno         TYPE string,
        ackdt         TYPE string,
        irn_status    TYPE string,
        signedinvoice TYPE string,
        signedqrcode  TYPE string,
        error_code    TYPE string,

      END OF ty_result.


    CLASS-METHODS parse_mock_response

      IMPORTING
        im_http_code     TYPE i
        im_response      TYPE string

      RETURNING
        VALUE(rs_result) TYPE ty_result.

    CLASS-METHODS parse_provider_response
      IMPORTING
        im_http_code     TYPE i
        im_response      TYPE string
      RETURNING
        VALUE(rs_result) TYPE ty_result.

  PRIVATE SECTION.


    TYPES:

      BEGIN OF ty_irn_data,

        irn           TYPE string,
        ackno         TYPE string,
        ackdt         TYPE string,
        status        TYPE string,
        signedinvoice TYPE string,
        signedqrcode  TYPE string,

      END OF ty_irn_data,


      BEGIN OF ty_govt_response,

        success TYPE string,
        data    TYPE ty_irn_data,

      END OF ty_govt_response,


      BEGIN OF ty_error_response,

        code    TYPE string,
        message TYPE string,

      END OF ty_error_response,


      BEGIN OF ty_api_response,

        document_status TYPE string,
        govt_response   TYPE ty_govt_response,
        error_response  TYPE ty_error_response,

      END OF ty_api_response.


ENDCLASS.



CLASS ZCL_EINV_RCM_RESPONSE IMPLEMENTATION.


  METHOD parse_mock_response.

    DATA ls_response TYPE ty_api_response.


    "==================================================
    " Default outcome - Unknown
    "==================================================

    rs_result-outcome   = gc_unknown.
    rs_result-http_code = im_http_code.


    "==================================================
    " STEP 01 - HTTP status validation
    "==================================================

    IF im_http_code = 0.

      rs_result-message =
        'No HTTP response. Submission outcome unknown.'.

      RETURN.

    ENDIF.


    IF im_http_code < 200 OR im_http_code >= 300.

      rs_result-message =
        |HTTP error { im_http_code }. Reconciliation required.|.

      RETURN.

    ENDIF.


    IF im_response IS INITIAL.

      rs_result-message =
        'Empty response received.'.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 02 - Deserialize JSON
    "==================================================

    TRY.

        /ui2/cl_json=>deserialize(
          EXPORTING
            json = im_response
          CHANGING
            data = ls_response
        ).

      CATCH cx_root.

        rs_result-message =
          'Response JSON could not be deserialized.'.

        RETURN.

    ENDTRY.


    "==================================================
    " STEP 03 - Extract response fields
    "==================================================

    rs_result-irn =
      ls_response-govt_response-data-irn.

    rs_result-ackno =
      ls_response-govt_response-data-ackno.

    rs_result-ackdt =
      ls_response-govt_response-data-ackdt.

    rs_result-irn_status =
      ls_response-govt_response-data-status.

    rs_result-signedinvoice =
      ls_response-govt_response-data-signedinvoice.

    rs_result-signedqrcode =
      ls_response-govt_response-data-signedqrcode.

    rs_result-error_code =
      ls_response-error_response-code.


    "==================================================
    " STEP 04 - Duplicate IRN
    "==================================================

    IF rs_result-error_code = 'DUPLICATE_IRN'.

      rs_result-message =
        'Duplicate IRN reported. Existing IRN reconciliation required.'.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 05 - Successful response
    "==================================================

    IF ls_response-document_status = 'SUCCESS'
       AND ls_response-govt_response-success = 'Y'.


      IF strlen( rs_result-irn ) <> 64

         OR rs_result-irn CN
           '0123456789abcdefABCDEF'.

        rs_result-message =
          'Success response contains an invalid IRN.'.

        RETURN.

      ENDIF.


      IF rs_result-ackno IS INITIAL
         OR rs_result-ackno CN '0123456789'.

        rs_result-message =
          'Acknowledgement number is missing or invalid.'.

        RETURN.

      ENDIF.


      IF rs_result-ackdt IS INITIAL
         OR rs_result-signedinvoice IS INITIAL
         OR rs_result-signedqrcode IS INITIAL
         OR rs_result-irn_status <> 'ACT'
         OR rs_result-error_code IS NOT INITIAL
         OR ls_response-error_response-message IS NOT INITIAL.

        rs_result-message =
          'Success response is incomplete or inconsistent.'.

        RETURN.

      ENDIF.


      rs_result-outcome = gc_success.

      rs_result-message =
        'Mock IRN response successfully validated.'.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 06 - Confirmed business rejection
    "==================================================

    IF ls_response-document_status = 'FAILED'

       AND ls_response-govt_response-success = 'N'

       AND rs_result-irn IS INITIAL

       AND rs_result-error_code = 'VALIDATION_ERROR'

       AND ls_response-error_response-message IS NOT INITIAL.


      rs_result-outcome = gc_error.

      rs_result-message =
        ls_response-error_response-message.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 07 - Unexpected response
    "==================================================

    rs_result-message =
      'Unexpected or incomplete API response. Review required.'.


  ENDMETHOD.


  METHOD parse_provider_response.

    TYPES:

      BEGIN OF ty_error_detail,
        errorcode    TYPE string,
        errormessage TYPE string,
      END OF ty_error_detail,

      tt_error_details TYPE STANDARD TABLE OF
        ty_error_detail WITH EMPTY KEY,

      BEGIN OF ty_provider_error,
        status          TYPE /ui2/cl_json=>json,
        errordetails    TYPE tt_error_details,
        detail          TYPE string,
        data            TYPE /ui2/cl_json=>json,
        infodtls        TYPE /ui2/cl_json=>json,
        document_status TYPE /ui2/cl_json=>json,
        govt_response   TYPE /ui2/cl_json=>json,
        error_response  TYPE /ui2/cl_json=>json,
        irn             TYPE /ui2/cl_json=>json,
        ackno           TYPE /ui2/cl_json=>json,
        ackdt           TYPE /ui2/cl_json=>json,
        signedinvoice   TYPE /ui2/cl_json=>json,
        signedqrcode    TYPE /ui2/cl_json=>json,
      END OF ty_provider_error,

      BEGIN OF ty_success_govt,
        success        TYPE string,
        data           TYPE ty_irn_data,
        error_response TYPE /ui2/cl_json=>json,
        errordetails   TYPE /ui2/cl_json=>json,
        detail         TYPE /ui2/cl_json=>json,
      END OF ty_success_govt,

      BEGIN OF ty_success_response,
        document_status TYPE string,
        govt_response   TYPE ty_success_govt,
      END OF ty_success_response.


    DATA:

      ls_error          TYPE ty_provider_error,

      ls_success        TYPE ty_success_response,

      lv_codes          TYPE string,

      lv_messages       TYPE string,

      lv_all_validation TYPE abap_bool,

      lv_body_upper     TYPE string.


    CLEAR rs_result.


    "==================================================
    " STEP 01 - Default to uncertain outcome
    "==================================================

    rs_result-outcome   = gc_unknown.

    rs_result-http_code = im_http_code.

    rs_result-message =
      'IRN outcome unknown. Reconciliation required.'.


    "==================================================
    " STEP 02 - No HTTP response
    "==================================================

    IF im_http_code = 0.

      rs_result-error_code = 'NO_RESPONSE'.

      rs_result-message =
        'No HTTP response. Submission outcome unknown.'.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 03 - Authentication failure
    "==================================================

    IF im_http_code = 401
       OR im_http_code = 403.

      rs_result-error_code = 'AUTHENTICATION'.

      rs_result-message =
        |HTTP { im_http_code }: Check API authentication.|.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 04 - Technical HTTP failures
    "==================================================

    IF im_http_code >= 500.

      rs_result-error_code =
        |HTTP_{ im_http_code }|.

      rs_result-message =
        |HTTP { im_http_code }: Reconciliation required.|.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 05 - Empty response
    "==================================================

    IF im_response IS INITIAL.

      rs_result-error_code = 'EMPTY_RESPONSE'.

      rs_result-message =
        'Empty provider response. Reconciliation required.'.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 06 - Detect HTML gateway/server responses
    "==================================================

    lv_body_upper = to_upper( im_response ).


    IF lv_body_upper CS '<HTML'
       OR lv_body_upper CS '<!DOCTYPE HTML'.


      IF lv_body_upper CS '504'.

        rs_result-error_code = 'HTTP_504'.

        rs_result-message =
          '504 Gateway timeout. Reconciliation required.'.


      ELSEIF lv_body_upper CS '500'.

        rs_result-error_code = 'HTTP_500'.

        rs_result-message =
          '500 Server error. Reconciliation required.'.


      ELSE.

        rs_result-error_code = 'HTML_RESPONSE'.

        rs_result-message =
          'Unexpected HTML response from provider.'.

      ENDIF.


      RETURN.

    ENDIF.


    "==================================================
    " STEP 07 - Deserialize actual provider response
    "==================================================

    TRY.

        DATA(lo_json) = NEW /ui2/cl_json(

          strict_mode = abap_true

          name_mappings = VALUE #(

            ( abap = 'STATUS'
              json = 'Status' )

            ( abap = 'ERRORDETAILS'
              json = 'ErrorDetails' )

            ( abap = 'ERRORCODE'
              json = 'ErrorCode' )

            ( abap = 'ERRORMESSAGE'
              json = 'ErrorMessage' )

            ( abap = 'DATA'
              json = 'Data' )

            ( abap = 'INFODTLS'
              json = 'InfoDtls' )

            ( abap = 'DETAIL'
              json = 'detail' )

            ( abap = 'DOCUMENT_STATUS'
              json = 'document_status' )

            ( abap = 'GOVT_RESPONSE'
              json = 'govt_response' )

            ( abap = 'ERROR_RESPONSE'
              json = 'error_response' )

            ( abap = 'SUCCESS'
              json = 'Success' )

            ( abap = 'IRN'
              json = 'Irn' )

            ( abap = 'ACKNO'
              json = 'AckNo' )

            ( abap = 'ACKDT'
              json = 'AckDt' )

            ( abap = 'SIGNEDINVOICE'
              json = 'SignedInvoice' )

            ( abap = 'SIGNEDQRCODE'
              json = 'SignedQRCode' )

          )

        ).


        lo_json->deserialize_int(

          EXPORTING
            json = im_response

          CHANGING
            data = ls_error

        ).


      CATCH cx_root.

        rs_result-error_code = 'INVALID_JSON'.

        rs_result-message =
          'Provider response JSON could not be interpreted.'.

        RETURN.

    ENDTRY.


    "==================================================
    " STEP 08 - Authentication error in JSON body
    "==================================================

    IF ls_error-detail IS NOT INITIAL.


      IF to_upper( ls_error-detail ) CS 'AUTHENTICATION'
         OR to_upper( ls_error-detail ) CS 'CREDENTIAL'.

        rs_result-error_code = 'AUTHENTICATION'.

        rs_result-message =
          'Authentication failed. Verify API credentials.'.


      ELSE.

        rs_result-error_code = 'PROVIDER_DETAIL'.

        rs_result-message =
          'Provider returned an unclassified error detail.'.

      ENDIF.


      RETURN.

    ENDIF.


    "Detect top-level success fields in mixed response envelopes.
    DATA(lv_flat_fields) = xsdbool(
      ( ls_error-irn IS NOT INITIAL AND ls_error-irn <> 'null' )
      OR ( ls_error-ackno IS NOT INITIAL AND ls_error-ackno <> 'null' )
      OR ( ls_error-ackdt IS NOT INITIAL AND ls_error-ackdt <> 'null' )
      OR ( ls_error-signedinvoice IS NOT INITIAL
           AND ls_error-signedinvoice <> 'null' )
      OR ( ls_error-signedqrcode IS NOT INITIAL
           AND ls_error-signedqrcode <> 'null' )
    ).

    "==================================================
    " STEP 09 - Process structured GST error details
    "==================================================

    IF ls_error-status = '0'
       AND ls_error-errordetails IS NOT INITIAL.


      lv_all_validation = abap_true.


      LOOP AT ls_error-errordetails
        INTO DATA(ls_detail).


        IF ls_detail-errorcode IS INITIAL
           OR ls_detail-errormessage IS INITIAL.

          lv_all_validation = abap_false.

        ENDIF.


        "Collect all error codes

        IF lv_codes IS INITIAL.

          lv_codes = ls_detail-errorcode.

        ELSE.

          lv_codes =
            |{ lv_codes },{ ls_detail-errorcode }|.

        ENDIF.


        "Collect all error messages

        IF lv_messages IS INITIAL.

          lv_messages =
            |[{ ls_detail-errorcode }] | &&
            ls_detail-errormessage.

        ELSE.

          lv_messages =
            |{ lv_messages }; | &&
            |[{ ls_detail-errorcode }] | &&
            ls_detail-errormessage.

        ENDIF.


        "Only recognized GST validation errors

        CASE ls_detail-errorcode.

          WHEN '2174'
            OR '2211'
            OR '2234'
            OR '2235'
            OR '2239'
            OR '2240'
            OR '2247'
            OR '2305'
            OR '3074'.

            "Recognized GST validation error

          WHEN OTHERS.

            lv_all_validation = abap_false.

        ENDCASE.


      ENDLOOP.


      rs_result-error_code = lv_codes.

      rs_result-message = lv_messages.


      "================================================
      " STEP 10 - Classify explicit validation rejection
      "================================================

      IF lv_all_validation = abap_true

         AND ls_error-status = '0'

         AND ls_error-data = 'null'

         AND ls_error-infodtls = 'null'

         AND ls_error-govt_response IS INITIAL

         AND ls_error-document_status IS INITIAL

         AND ls_error-irn IS INITIAL
         AND lv_flat_fields = abap_false

         AND ( ls_error-error_response IS INITIAL
            OR ls_error-error_response = 'null' )

         AND (

              im_http_code = 200
           OR im_http_code = 400
           OR im_http_code = 422

         ).


        rs_result-outcome = gc_error.

        rs_result-message = lv_messages.


      ELSE.


        rs_result-outcome = gc_unknown.

        rs_result-message =
          |{ lv_messages }; Reconciliation required.|.


      ENDIF.


      RETURN.

    ENDIF.


    "==================================================
    " STEP 11 - Identify successful provider response
    " Supports flat and nested response formats
    "==================================================

    DATA ls_irn_data TYPE ty_irn_data.

    rs_result-error_code = 'UNVERIFIED_RESPONSE'.
    rs_result-message =
      'Provider response requires IRN identity verification.'.

    IF im_http_code <> 200.
      RETURN.
    ENDIF.

    IF ( ls_error-document_status IS INITIAL
         OR ls_error-document_status = 'null' )
       AND ( ls_error-govt_response IS INITIAL
             OR ls_error-govt_response = 'null' ).

      " STEP 12A - Flat ExpoundTax response
      IF ls_error-irn IS INITIAL OR ls_error-irn = 'null'.
        RETURN.
      ENDIF.

      IF ls_error-errordetails IS NOT INITIAL
         OR ( ls_error-error_response IS NOT INITIAL
              AND ls_error-error_response <> 'null' )
         OR ( ls_error-data IS NOT INITIAL
              AND ls_error-data <> 'null' )
         OR ( ls_error-infodtls IS NOT INITIAL
              AND ls_error-infodtls <> 'null' )
         OR ls_error-detail IS NOT INITIAL.

        rs_result-error_code = 'RESPONSE_CONFLICT'.
        rs_result-message =
          'Flat success response contains conflicting information.'.
        RETURN.
      ENDIF.

      TRY.
          lo_json->deserialize_int(
            EXPORTING
              json = im_response
            CHANGING
              data = ls_irn_data
          ).
        CATCH cx_root.
          rs_result-error_code = 'INVALID_JSON'.
          rs_result-message =
            'Flat IRN response could not be interpreted.'.
          RETURN.
      ENDTRY.

    ELSE.

      " STEP 12B - Existing nested response validation

      IF ls_error-document_status IS INITIAL

         OR ls_error-document_status = 'null'

         OR ls_error-govt_response IS INITIAL

         OR ls_error-govt_response = 'null'.

        RETURN.

      ENDIF.


      "==================================================
      " STEP 12 - Reject conflicting response information
      "==================================================

      IF ls_error-errordetails IS NOT INITIAL

         OR ( ls_error-error_response IS NOT INITIAL
              AND ls_error-error_response <> 'null' )

         OR ( ls_error-status IS NOT INITIAL
              AND ls_error-status <> 'null' )

         OR ( ls_error-data IS NOT INITIAL
              AND ls_error-data <> 'null' )

         OR ( ls_error-infodtls IS NOT INITIAL
              AND ls_error-infodtls <> 'null' )

         OR lv_flat_fields = abap_true.


        rs_result-error_code = 'RESPONSE_CONFLICT'.

        rs_result-message =
          'Success response contains conflicting information.'.

        RETURN.

      ENDIF.


      "==================================================
      " STEP 13 - Deserialize nested success response
      "
      " Reuse existing TY_IRN_DATA.
      "==================================================

      TRY.

          lo_json->deserialize_int(

            EXPORTING
              json = im_response

            CHANGING
              data = ls_success

          ).


        CATCH cx_root.

          rs_result-error_code = 'INVALID_JSON'.

          rs_result-message =
            'Successful response JSON could not be interpreted.'.

          RETURN.

      ENDTRY.


      "==================================================
      " STEP 14 - Verify provider success indicators
      "==================================================

      IF ls_success-document_status <> 'SUCCESS'

         OR ls_success-govt_response-success <> 'Y'.


        rs_result-error_code = 'SUCCESS_NOT_CONFIRMED'.

        rs_result-message =
          'Provider success indicators not confirmed.'.

        RETURN.

      ENDIF.


      "Reject conflicting nested error information

      IF ( ls_success-govt_response-error_response
             IS NOT INITIAL

           AND ls_success-govt_response-error_response
             <> 'null' )

         OR ( ls_success-govt_response-errordetails
                IS NOT INITIAL

              AND ls_success-govt_response-errordetails
                <> 'null' )

         OR ( ls_success-govt_response-detail
                IS NOT INITIAL

              AND ls_success-govt_response-detail
                <> 'null' ).


        rs_result-error_code = 'RESPONSE_CONFLICT'.

        rs_result-message =
          'Conflicting government response information.'.

        RETURN.

      ENDIF.

      ls_irn_data = ls_success-govt_response-data.

    ENDIF.


    "==================================================
    " STEP 15 - Validate IRN
    "==================================================

    IF strlen( ls_irn_data-irn ) <> 64

       OR ls_irn_data-irn CN
            '0123456789abcdefABCDEF'.


      rs_result-error_code = 'INVALID_IRN'.

      rs_result-message =
        'Success response contains an invalid IRN.'.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 16 - Validate acknowledgement number
    "==================================================

    IF strlen( ls_irn_data-ackno ) <> 15

       OR ls_irn_data-ackno CN '0123456789'.


      rs_result-error_code = 'INVALID_ACKNO'.

      rs_result-message =
        'Acknowledgement number is missing or invalid.'.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 17 - Validate acknowledgement date
    "
    " Expected format: YYYY-MM-DD HH:MM:SS
    "==================================================

    IF strlen( ls_irn_data-ackdt ) <> 19.


      rs_result-error_code = 'INVALID_ACKDT'.

      rs_result-message =
        'Invalid acknowledgement date length.'.

      RETURN.

    ENDIF.



    IF ls_irn_data-ackdt+4(1) <> `-`

       OR ls_irn_data-ackdt+7(1) <> `-`

       OR ls_irn_data-ackdt+10(1) <> ` `

       OR ls_irn_data-ackdt+13(1) <> `:`

       OR ls_irn_data-ackdt+16(1) <> `:`.

      rs_result-error_code = 'INVALID_ACKDT'.

      rs_result-message =
        'Invalid acknowledgement date format.'.

      RETURN.

    ENDIF.



    DATA(lv_date_digits) =

      ls_irn_data-ackdt+0(4)  &&

      ls_irn_data-ackdt+5(2)  &&

      ls_irn_data-ackdt+8(2)  &&

      ls_irn_data-ackdt+11(2) &&

      ls_irn_data-ackdt+14(2) &&

      ls_irn_data-ackdt+17(2).


    IF lv_date_digits CN '0123456789'

       OR ls_irn_data-ackdt+5(2) < '01'

       OR ls_irn_data-ackdt+5(2) > '12'

       OR ls_irn_data-ackdt+8(2) < '01'

       OR ls_irn_data-ackdt+8(2) > '31'

       OR ls_irn_data-ackdt+11(2) > '23'

       OR ls_irn_data-ackdt+14(2) > '59'

       OR ls_irn_data-ackdt+17(2) > '59'.


      rs_result-error_code = 'INVALID_ACKDT'.

      rs_result-message =
        'Invalid acknowledgement date or time values.'.

      RETURN.

    ENDIF.


    "Validate calendar date

    DATA(lv_year) =
      CONV i( ls_irn_data-ackdt+0(4) ).

    DATA(lv_month) =
      CONV i( ls_irn_data-ackdt+5(2) ).

    DATA(lv_day) =
      CONV i( ls_irn_data-ackdt+8(2) ).

    DATA(lv_max_day) = 31.


    CASE lv_month.

      WHEN 4 OR 6 OR 9 OR 11.

        lv_max_day = 30.

      WHEN 2.

        lv_max_day = 28.

        IF lv_year MOD 400 = 0

           OR ( lv_year MOD 4 = 0
                AND lv_year MOD 100 <> 0 ).

          lv_max_day = 29.

        ENDIF.

    ENDCASE.


    IF lv_year = 0 OR lv_day > lv_max_day.

      rs_result-error_code = 'INVALID_ACKDT'.

      rs_result-message =
        'Invalid acknowledgement calendar date.'.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 18 - Verify active IRN status
    "==================================================

    IF ls_irn_data-status <> 'ACT'.


      rs_result-error_code = 'INVALID_IRN_STATUS'.

      rs_result-message =
        'Active IRN status not confirmed.'.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 19 - Validate signed invoice and QR code
    "==================================================

    IF ls_irn_data-signedinvoice IS INITIAL

       OR ls_irn_data-signedinvoice CO ' '
       OR ls_irn_data-signedinvoice = 'null'

       OR ls_irn_data-signedqrcode IS INITIAL

       OR ls_irn_data-signedqrcode CO ' '
       OR ls_irn_data-signedqrcode = 'null'.


      rs_result-error_code = 'MISSING_SIGNED_DATA'.

      rs_result-message =
        'Signed invoice or signed QR code is missing.'.

      RETURN.

    ENDIF.


    "Reject existing mock fixture values

    IF ls_irn_data-signedinvoice CP 'MOCK_*'

       OR ls_irn_data-signedqrcode CP 'MOCK_*'.


      rs_result-error_code = 'MOCK_RESPONSE'.

      rs_result-message =
        'Mock response is not permitted for productive processing.'.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 20 - Return validated IRN response
    "
    " Populate IRN fields only after all checks pass.
    "==================================================

    rs_result-irn =
      ls_irn_data-irn.

    rs_result-ackno =
      ls_irn_data-ackno.

    rs_result-ackdt =
      ls_irn_data-ackdt.

    rs_result-irn_status =
      ls_irn_data-status.

    rs_result-signedinvoice =
      ls_irn_data-signedinvoice.

    rs_result-signedqrcode =
      ls_irn_data-signedqrcode.


    CLEAR rs_result-error_code.

    rs_result-outcome = gc_success.

    rs_result-message =
      'Successful IRN response parsed.'.


    "==================================================
    " No database modification
    " No HTTP execution
    " No COMMIT
    " No ROLLBACK
    " No automatic retry
    "==================================================

  ENDMETHOD.
ENDCLASS.
