
CLASS zcl_einv_rcm_api_test DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.

    INTERFACES if_oo_adt_classrun.

  PRIVATE SECTION.

    CONSTANTS:

      gc_comm_scenario TYPE c LENGTH 30
        VALUE 'ZCOMM_TO_EXPOUNDTAX',

      gc_service_id    TYPE c LENGTH 40
           VALUE 'ZEXPTAX_IRN_GENERATE_REST',

      gc_api_method    TYPE c LENGTH 20
           VALUE 'GEN_EINV',

      gc_content_type  TYPE string
         VALUE 'application/json'.

ENDCLASS.



CLASS ZCL_EINV_RCM_API_TEST IMPLEMENTATION.


  METHOD if_oo_adt_classrun~main.

    CONSTANTS:

      lc_bukrs     TYPE bukrs
        VALUE '1000',

      lc_docno     TYPE zei_j_1ig_docno
        VALUE '5100000040',

      lc_year      TYPE gjahr
        VALUE '2026',

      lc_separator TYPE string
        VALUE '=================================================='.


    DATA:

      lv_json        TYPE string,
      lv_status      TYPE c LENGTH 1,
      lv_message     TYPE string,
      lv_gstin       TYPE string,
      lv_stage       TYPE string,
      lv_token       TYPE string,
      lv_username    TYPE string,
      lo_http_client TYPE REF TO if_web_http_client.


    out->write( lc_separator ).

    out->write(
      'RCM E-INVOICE - EXPOUNDTAX API TEST'
    ).

    out->write(
      'REQUEST PREPARATION MODE - NO HTTP SUBMISSION'
    ).

    out->write( lc_separator ).

    out->write( |Company Code : { lc_bukrs }| ).
    out->write( |Document No. : { lc_docno }| ).
    out->write( |Fiscal Year  : { lc_year }| ).


    TRY.

        DATA(lo_rcm) = NEW zcl_einv_rcm( ).


        "==============================================
        " STEP 01 - Read accounting document
        "==============================================

        lv_stage = 'DOCUMENT VALIDATION'.

        lo_rcm->get_document_data(
          EXPORTING
            im_bukrs   = lc_bukrs
            im_docno   = lc_docno
            im_year    = lc_year
          IMPORTING
            es_header  = DATA(ls_header)
            ev_status  = lv_status
            ev_message = lv_message
        ).

        IF lv_status <> zcl_einv_rcm=>gc_success.

          out->write(
            |Document validation failed: { lv_message }|
          ).

          RETURN.

        ENDIF.

        out->write( lc_separator ).

        out->write(
          'STEP 01 - DOCUMENT VALIDATED'
        ).

        out->write(
          |Document Type  : { ls_header-billingdocumenttype }|
        ).

        out->write(
          |Supplier       : { ls_header-supplier }|
        ).

        out->write(
          |Business Place : { ls_header-businessplace }|
        ).

        out->write(
          |Posting Date   : { ls_header-postingdate DATE = ISO }|
        ).


        "==============================================
        " STEP 02 - Generate complete RCM JSON
        "==============================================

        lv_stage = 'JSON GENERATION'.

        CLEAR:
          lv_status,
          lv_message.

        lo_rcm->create_full_json_preview(
          EXPORTING
            im_bukrs   = lc_bukrs
            im_docno   = lc_docno
            im_year    = lc_year
          IMPORTING
            ev_json    = lv_json
            ev_status  = lv_status
            ev_message = lv_message
        ).

        IF lv_status <> zcl_einv_rcm=>gc_success
           OR lv_json IS INITIAL.

          out->write(
            |JSON generation failed: { lv_message }|
          ).

          RETURN.

        ENDIF.

        out->write( lc_separator ).

        out->write(
          'STEP 02 - JSON GENERATED'
        ).

        out->write(
          |JSON Length: { strlen( lv_json ) }|
        ).


        "==============================================
        " STEP 03 - Determine recipient GSTIN
        "==============================================

        lv_stage = 'RECIPIENT GSTIN DETERMINATION'.

        CLEAR:
          lv_status,
          lv_message.

        lo_rcm->get_recipient_gstin(
          EXPORTING
            im_bukrs   = lc_bukrs
            im_bupla   = ls_header-businessplace
          IMPORTING
            ev_gstin   = lv_gstin
            ev_status  = lv_status
            ev_message = lv_message
        ).

        IF lv_status <> zcl_einv_rcm=>gc_success
           OR strlen( lv_gstin ) <> 15.

          out->write(
            |Recipient GSTIN validation failed: { lv_message }|
          ).

          RETURN.

        ENDIF.

        out->write( lc_separator ).

        out->write(
          'STEP 03 - RECIPIENT GSTIN DETERMINED'
        ).

        out->write(
          |Authentication GSTIN: { lv_gstin }|
        ).


        "==============================================
        " STEP 04 - Read existing API configuration
        "==============================================

        lv_stage = 'API CONFIGURATION'.

        SELECT param1,
               param2,
               param3

          FROM zei_api_url

          WHERE method = @gc_api_method
            AND param1 = @lv_gstin

          INTO TABLE @DATA(lt_api_config).


        out->write( lc_separator ).

        out->write(
          'STEP 04 - API CONFIGURATION CHECK'
        ).

        out->write(
          |Configuration records: { lines( lt_api_config ) }|
        ).


        IF lines( lt_api_config ) <> 1.

          out->write(
            'ERROR: API configuration missing or duplicated.'
          ).

          RETURN.

        ENDIF.


        DATA(ls_api_config) = lt_api_config[ 1 ].


        IF ls_api_config-param2 IS INITIAL
           OR ls_api_config-param3 IS INITIAL.

          out->write(
            'ERROR: API username or token is missing.'
          ).

          RETURN.

        ENDIF.


*        lv_username =
*          ls_api_config-param2.
*
*        lv_token =
*          |Token { ls_api_config-param3 }|.


        " Never display actual username or token

        out->write( 'API Username : Maintained' ).

        out->write( 'API Token    : Maintained' ).

        out->write( 'Configuration: SUCCESS' ).


        "==============================================
        " STEP 05 - Resolve communication destination
        "==============================================

        lv_stage = 'COMMUNICATION DESTINATION'.

        out->write( lc_separator ).

        out->write(
          'STEP 05 - COMMUNICATION DESTINATION'
        ).

        out->write(
          |Scenario: { gc_comm_scenario }|
        ).

        out->write(
          |Service : { gc_service_id }|
        ).


        DATA(lo_destination) =
  cl_http_destination_provider=>create_by_comm_arrangement(
    comm_scenario = gc_comm_scenario
    service_id    = gc_service_id
  ).


        out->write(
          'Communication Destination: RESOLVED'
        ).


        "==============================================
        " STEP 06 - Create HTTP client
        "==============================================

        lv_stage = 'HTTP CLIENT CREATION'.

        lo_http_client = cl_web_http_client_manager=>create_by_http_destination(
    i_destination = lo_destination
  ).


        out->write( lc_separator ).

        out->write(
          'STEP 06 - HTTP CLIENT CREATED'
        ).


        "==============================================
        " STEP 07 - Prepare HTTP request
        "==============================================

        lv_stage = 'HTTP REQUEST PREPARATION'.

        DATA(lo_request) =
          lo_http_client->get_http_request( ).


        lo_request->set_header_field(
          i_name  = 'Content-Type'
          i_value = gc_content_type
        ).


        lo_request->set_header_field(
          i_name  = 'Accept'
          i_value = 'application/json'
        ).


*        lo_request->set_header_field(
*          i_name  = 'Authorization'
*          i_value = lv_token
*        ).
*
*
*        lo_request->set_header_field(
*          i_name  = 'username'
*          i_value = lv_username
*        ).

        lo_request->set_header_field(
 i_name  = 'Authorization'
 i_value = 'Token TEST_ONLY'
).

        lo_request->set_header_field(
          i_name  = 'username'
          i_value = 'TEST_ONLY'
        ).


        lo_request->set_header_field(
          i_name  = 'gstin'
          i_value = lv_gstin
        ).


        lo_request->set_text(
          i_text = lv_json
        ).


        out->write( lc_separator ).

        out->write(
          'STEP 07 - HTTP REQUEST PREPARED'
        ).

        out->write(
          'Content-Type : application/json'
        ).

        out->write(
          'Accept       : application/json'
        ).

        out->write(
          'Authorization: Token ********'
        ).

        out->write(
          'Username     : ********'
        ).

        out->write(
          |GSTIN        : { lv_gstin }|
        ).

        out->write(
          |Body Length  : { strlen( lv_json ) } characters|
        ).


        "==============================================
        " STEP 08 - Close client without execution
        "==============================================

        lv_stage = 'HTTP CLIENT CLOSE'.

        lo_http_client->close( ).

        CLEAR:
          lv_token,
          lv_username,
          ls_api_config,
          lt_api_config.


        out->write( lc_separator ).

        out->write(
          'STEP 08 - HTTP CLIENT CLOSED'
        ).

        out->write(
          'No HTTP POST request executed.'
        ).

        out->write(
          'No IRN generated.'
        ).

        out->write(
          'No database update performed.'
        ).

        out->write(
          'FINAL TEST RESULT: SUCCESS'
        ).


      CATCH cx_root.

        IF lo_http_client IS BOUND.

          TRY.

              lo_http_client->close( ).

            CATCH cx_root.

              " Ignore secondary cleanup exception

          ENDTRY.

        ENDIF.

        CLEAR:
          lv_token,
          lv_username.

        out->write( lc_separator ).

        out->write(
          |Technical error during: { lv_stage }|
        ).

        out->write(
          'FINAL TEST RESULT: FAILED'
        ).

        out->write(
          'Inspect the failed stage using ADT debugger.'
        ).

    ENDTRY.


    out->write( lc_separator ).

    out->write(
      'END OF EXPOUNDTAX API PREPARATION TEST'
    ).

    out->write( lc_separator ).

  ENDMETHOD.
ENDCLASS.
