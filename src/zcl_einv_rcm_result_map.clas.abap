
CLASS zcl_einv_rcm_result_map DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.

    TYPES:

      BEGIN OF ty_mapping,

        valid   TYPE abap_bool,
        outcome TYPE c LENGTH 1,
        message TYPE string,
        has_irn TYPE abap_bool,
        has_log TYPE abap_bool,

        irn_row TYPE zei_invrefnum,
        log_row TYPE ztsd_ei_log,

      END OF ty_mapping.


    CLASS-METHODS map_mock_response

      IMPORTING
        is_request        TYPE zi_einv_rcm_req
        im_http_code      TYPE i
        im_response       TYPE string

      RETURNING
        VALUE(rs_mapping) TYPE ty_mapping.

    CLASS-METHODS map_provider_response
      IMPORTING
        is_request        TYPE zi_einv_rcm_req
        is_http           TYPE zcl_einv_rcm=>ty_http_result
      RETURNING
        VALUE(rs_mapping) TYPE ty_mapping.

  PRIVATE SECTION.

    CLASS-METHODS prepare_success_mapping
      IMPORTING
        is_request        TYPE zi_einv_rcm_req
        is_response       TYPE zcl_einv_rcm_response=>ty_result
      RETURNING
        VALUE(rs_mapping) TYPE ty_mapping.


ENDCLASS.



CLASS zcl_einv_rcm_result_map IMPLEMENTATION.


  METHOD map_mock_response.


    DATA:

      ls_irn TYPE zei_invrefnum,
      ls_log TYPE ztsd_ei_log.


    rs_mapping-valid = abap_false.


    "==================================================
    " STEP 01 - Restrict mapping to simulation requests
    "==================================================

    IF is_request-processingmode <> 'T'

       OR is_request-requeststatus <> 'SIMULATED'

       OR is_request-attemptcount <> 0.


      rs_mapping-message =
        'Only simulation requests are permitted.'.

      RETURN.


    ENDIF.


    "==================================================
    " STEP 02 - Restrict to verified test document
    "==================================================

    IF is_request-companycode <> '1000'

       OR is_request-accountingdocument <>
          '5100000040'

       OR is_request-fiscalyear <> '2026'

       OR is_request-documenttype <> 'RE'.


      rs_mapping-message =
        'Document is not permitted for simulation.'.

      RETURN.


    ENDIF.


    "==================================================
    " STEP 03 - Validate required request fields
    "==================================================

    IF is_request-businessplace IS INITIAL

       OR is_request-selfinvoicenumber IS INITIAL

       OR is_request-selfinvoicedate IS INITIAL

       OR strlen(
            is_request-recipientgstin ) <> 15.


      rs_mapping-message =
        'Processing request contains incomplete data.'.

      RETURN.


    ENDIF.


    "==================================================
    " STEP 04 - Execute reusable response parser
    "
    " No HTTP request is executed
    "==================================================

    DATA(ls_response) =
      zcl_einv_rcm_response=>parse_mock_response(

        im_http_code = im_http_code

        im_response = im_response

      ).


    rs_mapping-outcome = ls_response-outcome.

    rs_mapping-message = ls_response-message.


    IF ls_response-message IS INITIAL.

      rs_mapping-message =
        'Response parser returned an empty message.'.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 05 - Determine audit information
    "==================================================

    DATA(lv_date) =
      cl_abap_context_info=>get_system_date( ).

    DATA(lv_time) =
      cl_abap_context_info=>get_system_time( ).


    "==================================================
    " STEP 06 - Prepare common log fields
    "==================================================

    ls_log-bukrs =
      is_request-companycode.

    ls_log-docno =
      is_request-accountingdocument.

    ls_log-doc_year =
      is_request-fiscalyear.

    ls_log-doc_type =
      is_request-documenttype.

    ls_log-method = 'MOCK_GENERATE_IRN'.

    ls_log-erdat = lv_date.

    ls_log-uzeit = lv_time.

    ls_log-message = ls_response-message.


    "==================================================
    " STEP 07 - Map response outcome
    "==================================================

    CASE ls_response-outcome.


      WHEN zcl_einv_rcm_response=>gc_success.


        "----------------------------------------------
        " Validate mandatory success response fields
        "----------------------------------------------

        IF strlen( ls_response-irn ) <> 64

           OR ls_response-ackno IS INITIAL

           OR ls_response-ackdt IS INITIAL

           OR ls_response-irn_status <> 'ACT'

           OR ls_response-signedinvoice IS INITIAL

           OR ls_response-signedqrcode IS INITIAL.


          rs_mapping-message =
            'Incomplete successful IRN response.'.

          RETURN.


        ENDIF.


        "----------------------------------------------
        " Map document identification
        "----------------------------------------------

        ls_irn-bukrs =
          is_request-companycode.

        ls_irn-docno =
          is_request-accountingdocument.

        ls_irn-doc_year =
          is_request-fiscalyear.

        ls_irn-doc_type =
          is_request-documenttype.

        ls_irn-bupla =
          is_request-businessplace.

        ls_irn-odn =
          is_request-selfinvoicenumber.

        ls_irn-odn_date =
          is_request-selfinvoicedate.


        "----------------------------------------------
        " Map validated mock response
        "----------------------------------------------

        ls_irn-irn =
          ls_response-irn.

        ls_irn-ack_no =
          ls_response-ackno.

        ls_irn-ack_date =
          ls_response-ackdt.

        ls_irn-irn_status =
          ls_response-irn_status.

        ls_irn-signed_inv =
          ls_response-signedinvoice.

        ls_irn-signed_qrcode =
          ls_response-signedqrcode.


        "----------------------------------------------
        " Simulation audit information
        "----------------------------------------------

        ls_irn-version = 1.

        ls_irn-ernam = 'MOCK_TEST'.

        ls_irn-erdat = lv_date.

        ls_irn-erzet = lv_time.


        "----------------------------------------------
        " Validate target field lengths
        "
        " Prevent silent truncation of response values
        "----------------------------------------------

        IF CONV string( ls_irn-odn ) <>
           CONV string( is_request-selfinvoicenumber )

           OR CONV string( ls_irn-irn ) <>
              ls_response-irn

           OR CONV string( ls_irn-ack_no ) <>
              ls_response-ackno

           OR CONV string( ls_irn-ack_date ) <>
              ls_response-ackdt

           OR CONV string( ls_irn-signed_inv ) <>
              ls_response-signedinvoice

           OR CONV string( ls_irn-signed_qrcode ) <>
              ls_response-signedqrcode.


          rs_mapping-message =
            'IRN target field mapping mismatch.'.

          RETURN.


        ENDIF.


        ls_log-status = 'MOCK_SUCCESS'.

        rs_mapping-has_irn = abap_true.



      WHEN zcl_einv_rcm_response=>gc_error.


        "Confirmed business rejection
        "Do not prepare an IRN record

        ls_log-status = 'MOCK_REJECTED'.

        rs_mapping-has_irn = abap_false.



      WHEN zcl_einv_rcm_response=>gc_unknown.


        "Uncertain submission outcome
        "Do not prepare an IRN record

        ls_log-status = 'MOCK_UNKNOWN'.

        rs_mapping-has_irn = abap_false.



      WHEN OTHERS.


        rs_mapping-message =
          'Unsupported response outcome.'.

        RETURN.


    ENDCASE.


    "==================================================
    " STEP 08 - Return prepared structures
    "
    " NO INSERT
    " NO UPDATE
    " NO MODIFY DATABASE
    " NO COMMIT
    " NO HTTP EXECUTION
    "==================================================

    rs_mapping-irn_row = ls_irn.

    rs_mapping-log_row = ls_log.

    rs_mapping-has_log = abap_true.

    rs_mapping-valid = abap_true.


  ENDMETHOD.


  METHOD map_provider_response.

    DATA ls_response TYPE
      zcl_einv_rcm_response=>ty_result.


    CLEAR rs_mapping.


    "==================================================
    " STEP 01 - Validate productive request state
    "==================================================

    IF is_request-processingmode <> 'P'

       OR is_request-requeststatus <> 'PROCESSING'

       OR is_request-attemptcount <> 1.


      rs_mapping-message =
        'Invalid productive request state.'.

      RETURN.

    ENDIF.


    IF is_request-companycode IS INITIAL

       OR is_request-accountingdocument IS INITIAL

       OR is_request-fiscalyear IS INITIAL

              OR ( is_request-documenttype <> 'RE'
            AND is_request-documenttype <> 'VI'
            AND is_request-documenttype <> 'RR'
            AND is_request-documenttype <> 'VN' )
       OR is_request-businessplace IS INITIAL

       OR is_request-selfinvoicenumber IS INITIAL

       OR is_request-selfinvoicedate IS INITIAL

       OR strlen( is_request-recipientgstin ) <> 15.


      rs_mapping-message =
        'Incomplete productive request identity.'.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 02 - Validate HTTP submission result
    "==================================================

    IF is_http-post_attempted <> abap_true.


      rs_mapping-message =
        'No provider submission attempted.'.

      RETURN.

    ENDIF.


    IF is_http-status <> 'R'
       AND is_http-status <> 'U'.


      rs_mapping-message =
        'Invalid HTTP submission result.'.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 03 - Interpret provider response
    "==================================================

    IF is_http-status = 'U'.


      ls_response-outcome =
        zcl_einv_rcm_response=>gc_unknown.

      ls_response-http_code =
        is_http-http_code.

      ls_response-error_code =
        'SUBMISSION_UNKNOWN'.

      ls_response-message =
        'Submission outcome unknown.'.


    ELSE.


      ls_response =
        zcl_einv_rcm_response=>parse_provider_response(

          im_http_code = is_http-http_code

          im_response  = is_http-response_body

        ).


    ENDIF.


    "==================================================
    " STEP 04 - Map successful provider response
    "
    " Reuse previously verified success mapper.
    "==================================================

    IF ls_response-outcome =
         zcl_einv_rcm_response=>gc_success.


      DATA(ls_success_mapping) =
        prepare_success_mapping(

          is_request  = is_request

          is_response = ls_response

        ).


      IF ls_success_mapping-valid = abap_true

         AND ls_success_mapping-outcome = 'S'

         AND ls_success_mapping-has_irn = abap_true

         AND ls_success_mapping-has_log = abap_true.


        rs_mapping = ls_success_mapping.

        RETURN.

      ENDIF.


      "Mapping failure requires reconciliation

      CLEAR ls_response.

      ls_response-outcome =
        zcl_einv_rcm_response=>gc_unknown.

      ls_response-error_code =
        'IRN_MAPPING_FAILED'.

      ls_response-message =
        ls_success_mapping-message.


    ENDIF.


    "==================================================
    " STEP 05 - Prepare administrative information
    "==================================================

    DATA(lv_date) =
      cl_abap_context_info=>get_system_date( ).

    DATA(lv_time) =
      cl_abap_context_info=>get_system_time( ).


    "==================================================
    " STEP 06 - Prepare rejection / unknown result
    "==================================================

    rs_mapping-log_row = VALUE #(

      bukrs =
        is_request-companycode

      docno =
        is_request-accountingdocument

      doc_year =
        is_request-fiscalyear

      doc_type =
        is_request-documenttype

      method = 'GENERATE_IRN'

      erdat = lv_date

      uzeit = lv_time

    ).


    IF ls_response-outcome =
         zcl_einv_rcm_response=>gc_error.


      rs_mapping-outcome = 'E'.

      rs_mapping-log_row-status =
        'IRN Rejected'.


    ELSE.


      rs_mapping-outcome = 'U'.

      rs_mapping-log_row-status =
        'IRN Outcome Unknown'.


    ENDIF.


    "==================================================
    " STEP 07 - Prepare processing message
    "==================================================

    IF ls_response-message IS INITIAL.

      ls_response-message =
        'IRN response requires reconciliation.'.

    ENDIF.


    IF ls_response-error_code IS NOT INITIAL.


      rs_mapping-message =

        |[{ ls_response-error_code }] | &&

        ls_response-message.


    ELSE.


      rs_mapping-message =
        ls_response-message.


    ENDIF.


    rs_mapping-log_row-message =
      rs_mapping-message.


    "==================================================
    " STEP 08 - Return validated non-success mapping
    "==================================================

    CLEAR rs_mapping-irn_row.

    rs_mapping-has_irn = abap_false.

    rs_mapping-has_log = abap_true.

    rs_mapping-valid = abap_true.


    "==================================================
    " No database modification
    " No HTTP execution
    " No COMMIT
    " No ROLLBACK
    "==================================================

  ENDMETHOD.


  METHOD prepare_success_mapping.

    DATA:
      ls_irn TYPE zei_invrefnum,
      ls_log TYPE ztsd_ei_log.


    CLEAR rs_mapping.

    rs_mapping-valid   = abap_false.
    rs_mapping-outcome = 'U'.


    "==================================================
    " STEP 01 - Validate productive request state
    "==================================================

    IF is_request-processingmode <> 'P'
       OR is_request-requeststatus <> 'PROCESSING'
       OR is_request-attemptcount <> 1.

      rs_mapping-message =
        'Invalid productive request state.'.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 02 - Validate document identity
    "==================================================

    IF is_request-companycode IS INITIAL

       OR is_request-accountingdocument IS INITIAL

       OR is_request-fiscalyear IS INITIAL

             OR ( is_request-documenttype <> 'RE'
            AND is_request-documenttype <> 'VI'
            AND is_request-documenttype <> 'RR'
            AND is_request-documenttype <> 'VN' )

       OR is_request-businessplace IS INITIAL

       OR is_request-selfinvoicenumber IS INITIAL

       OR is_request-selfinvoicedate IS INITIAL

       OR strlen(
            is_request-recipientgstin ) <> 15.

      rs_mapping-message =
        'Incomplete productive request identity.'.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 03 - Require validated success response
    "==================================================

    IF is_response-outcome <>
         zcl_einv_rcm_response=>gc_success.

      rs_mapping-message =
        'Response is not a successful IRN result.'.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 04 - Validate IRN
    "==================================================

    IF strlen( is_response-irn ) <> 64

       OR is_response-irn CN
            '0123456789abcdefABCDEF'.

      rs_mapping-message =
        'Invalid IRN format.'.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 05 - Validate acknowledgement
    "==================================================

    IF strlen( is_response-ackno ) <> 15

       OR is_response-ackno CN '0123456789'

       OR is_response-ackdt IS INITIAL.

      rs_mapping-message =
        'Invalid IRN acknowledgement details.'.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 06 - Validate IRN status and signed data
    "==================================================

    IF is_response-irn_status <> 'ACT'

       OR is_response-signedinvoice IS INITIAL

       OR is_response-signedqrcode IS INITIAL.

      rs_mapping-message =
        'Incomplete successful IRN response.'.

      RETURN.

    ENDIF.


    "Never accept existing mock response values

    IF is_response-signedinvoice CP 'MOCK_*'

       OR is_response-signedqrcode CP 'MOCK_*'.

      rs_mapping-message =
        'Mock response is not permitted for productive mapping.'.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 07 - Determine audit information
    "==================================================

    DATA(lv_date) =
      cl_abap_context_info=>get_system_date( ).

    DATA(lv_time) =
      cl_abap_context_info=>get_system_time( ).

    DATA(lv_user) =
      cl_abap_context_info=>get_user_technical_name( ).


    "==================================================
    " STEP 08 - Prepare IRN reference record
    "==================================================

    TRY.

        ls_irn = VALUE #(

          bukrs =
            is_request-companycode

          docno =
            is_request-accountingdocument

          doc_year =
            is_request-fiscalyear

          doc_type =
            is_request-documenttype

          bupla =
            is_request-businessplace

          odn =
            is_request-selfinvoicenumber

          odn_date =
            is_request-selfinvoicedate

          irn =
            is_response-irn

          ack_no =
            is_response-ackno

          ack_date =
            is_response-ackdt

          irn_status = 'ACT'

          version = 1

          ernam = lv_user

          erdat = lv_date

          erzet = lv_time

          signed_inv =
            is_response-signedinvoice

          signed_qrcode =
            is_response-signedqrcode

        ).


      CATCH cx_root INTO DATA(lx_error).

        rs_mapping-message =
          |IRN result mapping failed: { lx_error->get_text( ) }|.

        RETURN.

    ENDTRY.


    "==================================================
    " STEP 09 - Prevent silent field truncation
    "==================================================

    IF CONV string( ls_irn-odn ) <>
         CONV string( is_request-selfinvoicenumber )

       OR CONV string( ls_irn-irn ) <>
            is_response-irn

       OR CONV string( ls_irn-ack_no ) <>
            is_response-ackno

       OR CONV string( ls_irn-ack_date ) <>
            is_response-ackdt

       OR CONV string( ls_irn-signed_inv ) <>
            is_response-signedinvoice

       OR CONV string( ls_irn-signed_qrcode ) <>
            is_response-signedqrcode.


      rs_mapping-message =
        'IRN target field mapping mismatch.'.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 10 - Prepare document processing log
    "==================================================

    ls_log = VALUE #(

      bukrs =
        is_request-companycode

      docno =
        is_request-accountingdocument

      doc_year =
        is_request-fiscalyear

      doc_type =
        is_request-documenttype

      method = 'GENERATE_IRN'

      erdat = lv_date

      uzeit = lv_time

      status = 'IRN Generated Successfully'

      message = 'Successful IRN response mapped.'

    ).


    "==================================================
    " STEP 11 - Return prepared result structures
    "==================================================

    rs_mapping-irn_row = ls_irn.

    rs_mapping-log_row = ls_log.

    rs_mapping-has_irn = abap_true.

    rs_mapping-has_log = abap_true.

    rs_mapping-outcome = 'S'.

    rs_mapping-message =
      'Successful IRN response mapped.'.

    rs_mapping-valid = abap_true.


    "==================================================
    " No database INSERT
    " No database UPDATE
    " No COMMIT
    " No ROLLBACK
    " No HTTP execution
    "==================================================

  ENDMETHOD.
ENDCLASS.
