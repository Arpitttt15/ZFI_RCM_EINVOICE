CLASS zcl_http_einv_rcm_exec DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    INTERFACES if_http_service_extension.

  PRIVATE SECTION.

    TYPES:
      BEGIN OF ty_input,
        operation      TYPE string,
        companycode    TYPE string,
        billingdocument TYPE string,
        fiscalyear     TYPE string,
        cancelreason   TYPE string,
        cancelremarks  TYPE string,
      END OF ty_input,

      BEGIN OF ty_result,
        status            TYPE string,
        http_code         TYPE i,
        staging_confirmed TYPE abap_bool,
        claim_committed   TYPE abap_bool,
        post_attempted    TYPE abap_bool,
        result_committed  TYPE abap_bool,
        message           TYPE string,
      END OF ty_result.

    CLASS-METHODS validate_input
      IMPORTING is_input TYPE ty_input
      RETURNING VALUE(rv_error) TYPE string.

    CLASS-METHODS get_release_blocker
      IMPORTING is_input TYPE ty_input
      RETURNING VALUE(rv_error) TYPE string.

    CLASS-METHODS execute_request
      IMPORTING is_input TYPE ty_input
      RETURNING VALUE(rs_result) TYPE ty_result.

    CLASS-METHODS finalize_result
      IMPORTING im_operation TYPE string
      CHANGING cs_result TYPE ty_result.

ENDCLASS.



CLASS ZCL_HTTP_EINV_RCM_EXEC IMPLEMENTATION.


  METHOD validate_input.

    IF is_input-operation <> 'CREATE'
       AND is_input-operation <> 'CANCEL'.
      rv_error = 'Unsupported operation.'.
      RETURN.
    ENDIF.

    "Use canonical keys from the selected Fiori row.
    "Validate as strings before conversion to DDIC fields.
    IF strlen( is_input-companycode ) <> 4
       OR is_input-companycode CN '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ'
       OR is_input-companycode = 'TST0'
       OR strlen( is_input-billingdocument ) <> 10
       OR is_input-billingdocument CN '0123456789'
       OR is_input-billingdocument = '0000000000'
       OR strlen( is_input-fiscalyear ) <> 4
       OR is_input-fiscalyear CN '0123456789'
       OR is_input-fiscalyear = '0000'.
      rv_error = 'Invalid accounting document identity.'.
      RETURN.
    ENDIF.

    IF is_input-operation = 'CREATE'.
      IF is_input-cancelreason IS NOT INITIAL
         OR is_input-cancelremarks IS NOT INITIAL.
        rv_error = 'Cancellation parameters are not permitted for generation.'.
      ENDIF.
      RETURN.
    ENDIF.

    IF is_input-cancelreason <> '1'
       AND is_input-cancelreason <> '2'
       AND is_input-cancelreason <> '3'
       AND is_input-cancelreason <> '4'.
      rv_error = 'Invalid cancellation reason.'.
      RETURN.
    ENDIF.

    DATA(lv_remarks) = is_input-cancelremarks.
    CONDENSE lv_remarks.
    IF lv_remarks IS INITIAL
       OR strlen( is_input-cancelremarks ) > 100.
      rv_error = 'Cancellation remarks must contain 1 to 100 characters.'.
      RETURN.
    ENDIF.

  ENDMETHOD.


  METHOD get_release_blocker.

    "Mandatory safety switches. No caller-supplied override.
    IF zcl_einv_rcm_request=>is_productive_enabled( ) <> abap_true
       OR zcl_einv_rcm=>is_live_irn_enabled( ) <> abap_true.
      rv_error = 'Live IRN processing is disabled.'.
      RETURN.
    ENDIF.

    IF is_input-operation = 'CANCEL'
       AND zcl_einv_rcm_cancel=>is_live_cancel_enabled( ) <> abap_true.
      rv_error = 'Live cancellation is disabled.'.
      RETURN.
    ENDIF.

    "HARD RELEASE BLOCKER - NOT a test switch.
    "Before replacing this blocker, implement and verify:
    "  1. Finance action and company-code authorization.
    "     The check must consume the requested company code as well
    "     as the action, and enforce display + action permission.
    "  2. Trusted system/client and provider endpoint ownership.
    "  3. Confirmed provider success/recovery contracts for this action.
    "  4. For cancellation: statutory and e-way bill eligibility.
    "  5. Guard every other mutating entry point, including RAP actions
    "     and existing worker APIs. Service IAM alone is insufficient.
    "Do not simply CLEAR rv_error or add a caller bypass.
    rv_error = 'Mandatory business and provider controls are pending.'.

  ENDMETHOD.


  METHOD finalize_result.

    "A successful HTTP transport is not a successful IRN operation.
    "Only committed, confirmed business results may report success.
    CASE cs_result-status.
      WHEN 'SUCCESS' OR 'CANCELLED'.
        IF cs_result-claim_committed = abap_true
           AND cs_result-post_attempted = abap_true
           AND cs_result-result_committed = abap_true
           AND ( ( im_operation = 'CREATE'
                   AND cs_result-status = 'SUCCESS'
                   AND cs_result-staging_confirmed = abap_true )
                 OR ( im_operation = 'CANCEL'
                      AND cs_result-status = 'CANCELLED' ) ).
          cs_result-http_code = 200.
          cs_result-message = 'IRN operation completed.'.
          RETURN.
        ENDIF.
      WHEN 'REJECTED' OR 'PREP_ERROR'.
        IF cs_result-claim_committed = abap_true
           AND cs_result-result_committed = abap_true
           AND ( ( cs_result-status = 'REJECTED'
                   AND cs_result-post_attempted = abap_true )
                 OR ( cs_result-status = 'PREP_ERROR'
                      AND cs_result-post_attempted = abap_false ) ).
          cs_result-http_code = 409.
          cs_result-message = 'Operation not completed. Review processing status.'.
          RETURN.
        ENDIF.
      WHEN 'BLOCKED'.
        IF cs_result-staging_confirmed = abap_false
           AND cs_result-claim_committed = abap_false
           AND cs_result-post_attempted = abap_false
           AND cs_result-result_committed = abap_false.
          cs_result-http_code = 403.
          cs_result-message = 'Operation blocked by backend controls.'.
          RETURN.
        ENDIF.
      WHEN OTHERS.
        "Uncertain or unsupported worker outcome.
    ENDCASE.

    cs_result-status = 'UNKNOWN'.
    cs_result-http_code = 409.
    cs_result-message = 'Outcome not confirmed. Refresh and reconcile; do not resubmit.'.

  ENDMETHOD.


  METHOD execute_request.

    CLEAR rs_result.
    rs_result-status = 'INVALID_REQUEST'.
    rs_result-http_code = 400.
    rs_result-message = validate_input( is_input ).
    IF rs_result-message IS NOT INITIAL.
      RETURN.
    ENDIF.

    "No document lookup, write, commit or provider call before release gate.
    rs_result-status = 'BLOCKED'.
    rs_result-http_code = 403.
    rs_result-message = get_release_blocker( is_input ).
    IF rs_result-message IS NOT INITIAL.
      RETURN.
    ENDIF.

    DATA(lv_bukrs) = CONV bukrs( is_input-companycode ).
    DATA(lv_docno) = CONV zei_j_1ig_docno( is_input-billingdocument ).
    DATA(lv_year) = CONV gjahr( is_input-fiscalyear ).
    DATA lv_type TYPE zei_invrefnum-doc_type.
    DATA lv_staging_open TYPE abap_bool.

    TRY.
        "Resolve the actual FI document type on the server.
        "Do not trust a type, GSTIN, IRN, status or mode from the browser.
        SELECT billingdocumenttype, irnstatus1, irnrecordcount,
               rcmrequeststatus, rcmrequestmode, rcmattemptcount,
               rcmcancelstatus, irn, ackno, ackdate, canceldate,
               businessplace, businessplacecount, suppliercount,
               irnbusinessplace
          FROM zi_billing_inv_rcm
          WHERE companycode = @lv_bukrs
            AND billingdocument = @lv_docno
            AND fiscalyear = @lv_year
          INTO TABLE @DATA(lt_documents) UP TO 2 ROWS.

        IF lines( lt_documents ) <> 1.
          rs_result-http_code = 409.
          rs_result-message = 'Document is not uniquely eligible for RCM processing.'.
          RETURN.
        ENDIF.

        DATA(ls_document) = lt_documents[ 1 ].
        lv_type = ls_document-billingdocumenttype.
        IF lv_type <> 'RE'
           OR ls_document-businessplace IS INITIAL
           OR ls_document-businessplacecount <> 1
           OR ls_document-suppliercount <> 1.
          rs_result-http_code = 409.
          rs_result-message = 'Document is not eligible for the current RCM scope.'.
          RETURN.
        ENDIF.

        CASE is_input-operation.
          WHEN 'CREATE'.

            IF ls_document-irnstatus1 <> 'Pending'
               OR ls_document-irnrecordcount <> 0
               OR ls_document-rcmcancelstatus <> 'NOT_QUEUED'
               OR ( ls_document-rcmrequeststatus <> 'NOT_QUEUED'
                    AND ls_document-rcmrequeststatus <> 'QUEUED' ).
              rs_result-http_code = 409.
              rs_result-message = 'Existing IRN or request requires review; do not resubmit.'.
              RETURN.
            ENDIF.

            IF ls_document-rcmrequeststatus = 'QUEUED'
               AND ( ls_document-rcmrequestmode <> 'P'
                     OR ls_document-rcmattemptcount <> 0 ).
              rs_result-http_code = 409.
              rs_result-message = 'Queued request is not eligible for processing.'.
              RETURN.
            ENDIF.

            "LUW 1: stage using the existing RAP EML implementation.
            "Do not call the public Fiori RAP handler recursively.
            DATA(lo_stage) = NEW zcl_einv_rcm_request( ).
            lv_staging_open = abap_true.
            DATA(ls_stage) = lo_stage->stage_productive(
              im_bukrs = lv_bukrs
              im_docno = lv_docno
              im_year  = lv_year ).

            IF ( ls_stage-status <> zcl_einv_rcm_request=>gc_success
                 AND ls_stage-status <> zcl_einv_rcm_request=>gc_duplicate )
               OR ls_stage-documenttype <> lv_type.
              ROLLBACK ENTITIES.
              CLEAR lv_staging_open.
              rs_result-http_code = 409.
              rs_result-message = 'Request staging rejected. Refresh and review the document.'.
              RETURN.
            ENDIF.

            "D means identical, previously queued request (attempt 0),
            "as checked by stage_productive. Never replay a provider POST.
            IF ls_stage-status = zcl_einv_rcm_request=>gc_success.
              rs_result-status = 'UNKNOWN'.
              rs_result-http_code = 409.
              rs_result-message = 'Staging commit not confirmed. Refresh and reconcile.'.
              COMMIT ENTITIES RESPONSE OF zi_einv_rcm_req
                FAILED DATA(ls_save_failed).
              DATA(lv_commit_rc) = sy-subrc.
              IF lv_commit_rc <> 0 OR ls_save_failed IS NOT INITIAL.
                ROLLBACK ENTITIES.
                CLEAR lv_staging_open.
                RETURN.
              ENDIF.
              CLEAR lv_staging_open.
            ELSE.
              "No new staging changes expected; clear EML read context.
              ROLLBACK ENTITIES.
              CLEAR lv_staging_open.
            ENDIF.

            "Confirm the durable queue, including original payload.
            SELECT SINGLE req_status, proc_mode, attempt_count
              FROM zteinv_rcm_req
              WHERE bukrs = @lv_bukrs
                AND docno = @lv_docno
                AND doc_year = @lv_year
                AND doc_type = @lv_type
              INTO @DATA(ls_queued).
            IF sy-subrc <> 0
               OR ls_queued-req_status <> 'QUEUED'
               OR ls_queued-proc_mode <> 'P'
               OR ls_queued-attempt_count <> 0.
              rs_result-status = 'UNKNOWN'.
              rs_result-http_code = 409.
              rs_result-message = 'Queue readback not confirmed. Refresh and reconcile.'.
              RETURN.
            ENDIF.

            SELECT SINGLE einv_json FROM ztsd_einv_json
              WHERE bukrs = @lv_bukrs
                AND docno = @lv_docno
                AND doc_year = @lv_year
                AND doc_type = @lv_type
              INTO @DATA(lv_saved_json).
            IF sy-subrc <> 0 OR lv_saved_json IS INITIAL
               OR lv_saved_json <> ls_stage-json_payload.
              rs_result-status = 'UNKNOWN'.
              rs_result-http_code = 409.
              rs_result-message = 'Queued payload readback not confirmed. Do not resubmit.'.
              RETURN.
            ENDIF.

            rs_result-staging_confirmed = abap_true.

            "LUWs 2 and 3 are owned by the existing generation worker.
            "It claims, commits, posts once and completes its result.
            DATA(ls_gen) = zcl_einv_rcm_result_tx=>run_productive(
              im_bukrs = lv_bukrs
              im_docno = lv_docno
              im_year  = lv_year
              im_type  = lv_type ).

            rs_result-status           = ls_gen-request_status.
            rs_result-claim_committed  = ls_gen-claim_committed.
            rs_result-post_attempted   = ls_gen-post_attempted.
            rs_result-result_committed = ls_gen-result_committed.

          WHEN 'CANCEL'.

            IF ls_document-irnstatus1 <> 'Active'
               OR ls_document-irnrecordcount <> 1
               OR ls_document-irn IS INITIAL
               OR ls_document-ackno IS INITIAL
               OR ls_document-ackdate IS INITIAL
               OR ls_document-canceldate IS NOT INITIAL
               OR ls_document-irnbusinessplace <> ls_document-businessplace
               OR ls_document-rcmrequeststatus <> 'SUCCESS'
               OR ls_document-rcmrequestmode <> 'P'
               OR ls_document-rcmattemptcount <> 1
               OR ls_document-rcmcancelstatus <> 'NOT_QUEUED'.
              rs_result-http_code = 409.
              rs_result-message = 'Active RCM IRN is not eligible for cancellation.'.
              RETURN.
            ENDIF.

            DATA(ls_payload) = zcl_einv_rcm_cancel=>build_payload(
              im_irn = CONV string( ls_document-irn )
              im_reason = is_input-cancelreason
              im_remarks = is_input-cancelremarks ).
            IF ls_payload-success <> abap_true.
              rs_result-http_code = 400.
              rs_result-status = 'INVALID_REQUEST'.
              rs_result-message = 'Cancellation payload validation failed.'.
              RETURN.
            ENDIF.

            "Cancellation worker owns both of its LUWs. It repeats
            "identity/window checks and acquires a unique claim.
            DATA(ls_can) = zcl_einv_rcm_cancel_tx=>run_productive(
              im_bukrs   = lv_bukrs
              im_docno   = lv_docno
              im_year    = lv_year
              im_type    = lv_type
              im_reason  = is_input-cancelreason
              im_remarks = is_input-cancelremarks ).

            rs_result-status           = ls_can-request_status.
            rs_result-claim_committed  = ls_can-claim_committed.
            rs_result-post_attempted   = ls_can-post_attempted.
            rs_result-result_committed = ls_can-result_committed.

        ENDCASE.

        finalize_result(
          EXPORTING im_operation = is_input-operation
          CHANGING cs_result = rs_result ).

      CATCH cx_root.
        "Only roll back EML staging owned here. Workers own their LUWs.
        "A committed claim is never removed by this handler.
        IF lv_staging_open = abap_true.
          ROLLBACK ENTITIES.
        ENDIF.
        rs_result-status = 'UNKNOWN'.
        rs_result-http_code = 500.
        rs_result-message = 'Execution interrupted. Refresh and reconcile; do not resubmit.'.
    ENDTRY.

  ENDMETHOD.


  METHOD if_http_service_extension~handle_request.

    DATA ls_result TYPE ty_result.

    TRY.
        "SAP session-bound CSRF handling. GET only fetches a token.
        response->set_header_field(
          i_name = 'Cache-Control' i_value = 'no-store' ).
        DATA(lv_method) = request->get_method( ).
        DATA(lv_csrf) = to_lower( request->get_header_field(
          i_name = 'X-CSRF-Token' ) ).

        IF lv_method <> 'POST' AND lv_method <> 'GET'.
          response->set_header_field( i_name = 'Allow' i_value = 'GET, POST' ).
          ls_result = VALUE #( status = 'METHOD_NOT_ALLOWED' http_code = 405
                               message = 'Only POST or CSRF token GET is supported.' ).
        ELSEIF lv_method = 'GET' AND lv_csrf <> 'fetch'.
          ls_result = VALUE #( status = 'METHOD_NOT_ALLOWED' http_code = 405
                               message = 'GET is reserved for CSRF token retrieval.' ).
          response->set_header_field( i_name = 'Allow' i_value = 'GET, POST' ).
        ELSEIF lv_method = 'POST' AND ( lv_csrf IS INITIAL OR lv_csrf = 'fetch' ).
          ls_result = VALUE #( status = 'CSRF_REQUIRED' http_code = 403
                               message = 'Valid CSRF token required.' ).
        ELSE.
          DATA(lv_valid) = cl_http_service_utility=>handle_csrf(
            EXPORTING request = request response = response ).
          IF lv_valid <> abap_true OR lv_method = 'GET'.
            RETURN.
          ENDIF.

          DATA(lv_content_type) = to_lower( request->get_header_field(
            i_name = 'Content-Type' ) ).
          DATA: lv_media_type TYPE string,
                lv_unused TYPE string.
          SPLIT lv_content_type AT ';' INTO lv_media_type lv_unused.
          CONDENSE lv_media_type.
          IF lv_media_type <> 'application/json'.
            ls_result = VALUE #( status = 'UNSUPPORTED_MEDIA' http_code = 415
                                 message = 'Content-Type application/json required.' ).
          ELSE.
            DATA(lv_body) = request->get_text( ).
            IF lv_body IS INITIAL OR strlen( lv_body ) > 8192.
              ls_result = VALUE #( status = 'INVALID_REQUEST' http_code = 400
                                   message = 'Invalid request body.' ).
            ELSE.
              DATA ls_input TYPE ty_input.
              TRY.
                  DATA(lo_json) = NEW /ui2/cl_json(
                    strict_mode = abap_true
                    pretty_name = /ui2/cl_json=>pretty_mode-low_case ).
                  lo_json->deserialize_int(
                    EXPORTING json = lv_body
                    CHANGING data = ls_input ).
                CATCH cx_root.
                  ls_result = VALUE #( status = 'INVALID_REQUEST' http_code = 400
                                       message = 'Invalid request JSON.' ).
              ENDTRY.
              IF ls_result-http_code IS INITIAL.
                ls_result = execute_request( ls_input ).
              ENDIF.
            ENDIF.
          ENDIF.
        ENDIF.

        response->set_header_field(
          i_name = 'Content-Type' i_value = 'application/json; charset=utf-8' ).
        DATA(lv_reason) = SWITCH string( ls_result-http_code
          WHEN 200 THEN 'OK'
          WHEN 400 THEN 'Bad Request'
          WHEN 403 THEN 'Forbidden'
          WHEN 405 THEN 'Method Not Allowed'
          WHEN 409 THEN 'Conflict'
          WHEN 415 THEN 'Unsupported Media Type'
          ELSE 'Internal Server Error' ).
        response->set_status( i_code = ls_result-http_code i_reason = lv_reason ).
        response->set_text( /ui2/cl_json=>serialize(
          data = ls_result pretty_name = /ui2/cl_json=>pretty_mode-low_case ) ).

      CATCH cx_root.
        "No provider payloads, credentials or stack details are disclosed.
        "An HTTP failure may occur after a commit: never advise blind retry.
        TRY.
            response->set_header_field( i_name = 'Content-Type' i_value = 'application/json' ).
            response->set_status( i_code = 500 i_reason = 'Internal Server Error' ).
            response->set_text(
              `{"status":"UNKNOWN","message":"Refresh and reconcile; do not resubmit."}` ).
          CATCH cx_root.
            RETURN.
        ENDTRY.
    ENDTRY.

  ENDMETHOD.
ENDCLASS.
