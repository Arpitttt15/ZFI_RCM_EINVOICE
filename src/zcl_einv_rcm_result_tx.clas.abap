CLASS zcl_einv_rcm_result_tx DEFINITION
  PUBLIC
  FINAL
  CREATE PRIVATE.

  PUBLIC SECTION.

    "==================================================
    " Transaction persistence result
    "==================================================
    TYPES:
      BEGIN OF ty_result,
        success           TYPE abap_bool,
        rollback_required TYPE abap_bool,
        irn_written       TYPE abap_bool,
        log_written       TYPE abap_bool,
        message           TYPE string,
      END OF ty_result.

    "==================================================
    " Productive worker result
    "==================================================
    TYPES:
      BEGIN OF ty_worker_result,
        request_status   TYPE zteinv_rcm_req-req_status,
        claim_committed  TYPE abap_bool,
        post_attempted   TYPE abap_bool,
        result_committed TYPE abap_bool,
        message          TYPE string,
      END OF ty_worker_result.

    "==================================================
    " Simulation methods
    "==================================================
    CLASS-METHODS on_rap_save
      IMPORTING
        is_request TYPE zi_einv_rcm_req.

    CLASS-METHODS remember_completion
      IMPORTING
        is_request           TYPE zi_einv_rcm_req
        iv_json              TYPE string
        is_mapping           TYPE zcl_einv_rcm_result_map=>ty_mapping
      RETURNING
        VALUE(rv_registered) TYPE abap_bool.

    CLASS-METHODS is_completion_allowed
      IMPORTING
        is_request        TYPE zi_einv_rcm_req
        iv_json           TYPE string
      RETURNING
        VALUE(rv_allowed) TYPE abap_bool.

    CLASS-METHODS clear_completions.

    "==================================================
    " Productive processing methods
    "==================================================
    CLASS-METHODS run_productive
      IMPORTING
        im_bukrs         TYPE bukrs
        im_docno         TYPE zei_j_1ig_docno
        im_year          TYPE gjahr
        im_type          TYPE zei_invrefnum-doc_type
      RETURNING
        VALUE(rs_result) TYPE ty_worker_result.

    TYPES:
      BEGIN OF ty_claim_result,
        claim_staged TYPE abap_bool,
        outcome      TYPE c LENGTH 16,
        message      TYPE string,
      END OF ty_claim_result.

    TYPES:
      BEGIN OF ty_dispatch_result,
        result_staged  TYPE abap_bool,
        already_saved  TYPE abap_bool,
        request_status TYPE zteinv_rcm_req-req_status,
        message        TYPE string,
      END OF ty_dispatch_result.

    CLASS-METHODS dispatch_from_invoice
      IMPORTING
                im_bukrs         TYPE bukrs
                im_docno         TYPE zei_j_1ig_docno
                im_year          TYPE gjahr
                im_type          TYPE zei_invrefnum-doc_type
                iv_recovery      TYPE abap_bool
      RETURNING VALUE(rs_result) TYPE ty_dispatch_result.

    CLASS-METHODS clear_rap_dispatch_context.

    CLASS-METHODS claim_from_invoice
      IMPORTING
        im_bukrs         TYPE bukrs
        im_docno         TYPE zei_j_1ig_docno
        im_year          TYPE gjahr
        im_type          TYPE zei_invrefnum-doc_type
      RETURNING
        VALUE(rs_result) TYPE ty_claim_result.

    CLASS-METHODS authorize_claim_action
      IMPORTING
        is_request        TYPE zi_einv_rcm_req
      RETURNING
        VALUE(rv_allowed) TYPE abap_bool.

    CLASS-METHODS is_claim_save_owner
      IMPORTING
        is_request        TYPE zi_einv_rcm_req
      RETURNING
        VALUE(rv_allowed) TYPE abap_bool.

    CLASS-METHODS clear_rap_claim_context.

    CLASS-METHODS is_claim_owner
      IMPORTING
        is_request        TYPE zi_einv_rcm_req
      RETURNING
        VALUE(rv_allowed) TYPE abap_bool.

    CLASS-METHODS get_prod_target
      IMPORTING
        is_request        TYPE zi_einv_rcm_req
      RETURNING
        VALUE(rs_request) TYPE zi_einv_rcm_req.

    CLASS-METHODS is_prod_completion_allowed
      IMPORTING
        is_request        TYPE zi_einv_rcm_req
        iv_json           TYPE string
      RETURNING
        VALUE(rv_allowed) TYPE abap_bool.

    CLASS-METHODS save_prod_result
      IMPORTING
        is_request       TYPE zi_einv_rcm_req
      RETURNING
        VALUE(rs_result) TYPE ty_result.

    CLASS-METHODS is_rap_transition_enabled
      IMPORTING
        is_request        TYPE zi_einv_rcm_req
      RETURNING
        VALUE(rv_allowed) TYPE abap_bool.

  PROTECTED SECTION.

  PRIVATE SECTION.

    "Normal dispatch requires verified provider idempotency.
    CONSTANTS gc_dispatch_contract_verified
      TYPE abap_bool VALUE abap_true.

    "Recovery submission requires verified provider contract.
    CONSTANTS gc_recovery_contract_verified
      TYPE abap_bool VALUE abap_false.

    "==================================================
    " Database persistence
    "==================================================
    CLASS-METHODS persist_mock
      IMPORTING
        is_request       TYPE zi_einv_rcm_req
        is_mapping       TYPE zcl_einv_rcm_result_map=>ty_mapping
      RETURNING
        VALUE(rs_result) TYPE ty_result.

    CLASS-METHODS write_rows
      IMPORTING
        is_mapping       TYPE zcl_einv_rcm_result_map=>ty_mapping
      RETURNING
        VALUE(rs_result) TYPE ty_result.

    "==================================================
    " Private ABAP Unit test adapter
    "==================================================
    CLASS-DATA go_test_sink
      TYPE REF TO zif_einv_rcm_save_probe.

    "==================================================
    " Simulation completion buffer
    "==================================================
    TYPES:
      BEGIN OF ty_completion,
        company_code        TYPE zi_einv_rcm_req-companycode,
        accounting_document TYPE zi_einv_rcm_req-accountingdocument,
        fiscal_year         TYPE zi_einv_rcm_req-fiscalyear,
        document_type       TYPE zi_einv_rcm_req-documenttype,
        request             TYPE zi_einv_rcm_req,
        json_payload        TYPE string,
        mapping             TYPE zcl_einv_rcm_result_map=>ty_mapping,
        dispatched          TYPE abap_bool,
      END OF ty_completion,

      tt_completions TYPE SORTED TABLE OF ty_completion
        WITH UNIQUE KEY
          company_code
          accounting_document
          fiscal_year
          document_type.

    CLASS-DATA gt_completions TYPE tt_completions.

    "==================================================
    " Productive worker context
    " Restricted to the current internal session
    "==================================================
    CLASS-DATA:
      gv_worker_running TYPE abap_bool,
      gv_claim_pending  TYPE abap_bool,
      gv_result_ready   TYPE abap_bool,
      gv_result_written TYPE abap_bool,
      gs_worker_key     TYPE zi_einv_rcm_req,
      gs_worker_before  TYPE zi_einv_rcm_req,
      gs_worker_final   TYPE zi_einv_rcm_req,
      gv_worker_json    TYPE string,
      gs_worker_mapping TYPE zcl_einv_rcm_result_map=>ty_mapping.

    TYPES ty_rap_claim_phase TYPE c LENGTH 1.

    CONSTANTS:
      gc_rap_claim_action   TYPE ty_rap_claim_phase VALUE 'A',
      gc_rap_claim_consumed TYPE ty_rap_claim_phase VALUE 'C',
      gc_rap_claim_save     TYPE ty_rap_claim_phase VALUE 'S'.

    TYPES:
      BEGIN OF ty_rap_claim_context,
        phase              TYPE ty_rap_claim_phase,
        client             TYPE zteinv_rcm_req-client,
        companycode        TYPE zi_einv_rcm_req-companycode,
        accountingdocument TYPE zi_einv_rcm_req-accountingdocument,
        fiscalyear         TYPE zi_einv_rcm_req-fiscalyear,
        documenttype       TYPE zi_einv_rcm_req-documenttype,
        created_by         TYPE zteinv_rcm_req-created_by,
      END OF ty_rap_claim_context.

    CLASS-DATA gs_rap_claim TYPE ty_rap_claim_context.

    CLASS-METHODS stage_rap_claim
      IMPORTING
        im_bukrs         TYPE bukrs
        im_docno         TYPE zei_j_1ig_docno
        im_year          TYPE gjahr
        im_type          TYPE zei_invrefnum-doc_type
      RETURNING
        VALUE(rs_result) TYPE ty_claim_result.

    CLASS-METHODS is_rap_claim_enabled
      RETURNING
        VALUE(rv_enabled) TYPE abap_bool.

    CLASS-METHODS matches_rap_claim_context
      IMPORTING
        is_request        TYPE zi_einv_rcm_req
        iv_phase          TYPE ty_rap_claim_phase
      RETURNING
        VALUE(rv_allowed) TYPE abap_bool.

    TYPES ty_generation_logs TYPE STANDARD TABLE OF ztsd_ei_log WITH EMPTY KEY.

    CLASS-DATA gv_rap_dispatch TYPE abap_bool.
    CLASS-DATA gs_recovery_log TYPE ztsd_ei_log.
    CLASS-DATA gv_recovery_audit TYPE string.

    CLASS-METHODS stage_rap_dispatch
      IMPORTING
                im_bukrs         TYPE bukrs
                im_docno         TYPE zei_j_1ig_docno
                im_year          TYPE gjahr
                im_type          TYPE zei_invrefnum-doc_type
                iv_recovery      TYPE abap_bool
      RETURNING VALUE(rs_result) TYPE ty_dispatch_result.

    CLASS-METHODS prepare_rap_result
      IMPORTING
                is_http         TYPE zcl_einv_rcm=>ty_http_result
                iv_recovery     TYPE abap_bool
      RETURNING VALUE(rv_ready) TYPE abap_bool.

    CLASS-METHODS has_verified_saved_irn
      IMPORTING
                is_request      TYPE zi_einv_rcm_req
                it_log          TYPE ty_generation_logs
      RETURNING VALUE(rv_found) TYPE abap_bool.

    CLASS-METHODS processing_log_matches
      IMPORTING is_request        TYPE zi_einv_rcm_req
      RETURNING VALUE(rv_allowed) TYPE abap_bool.

    CLASS-METHODS clear_worker_context.

    CLASS-METHODS get_prod_mapping_status
      IMPORTING
        is_request       TYPE zi_einv_rcm_req
        is_mapping       TYPE zcl_einv_rcm_result_map=>ty_mapping
      RETURNING
        VALUE(rv_status) TYPE zteinv_rcm_req-req_status.

    "Private isolated ABAP Unit execution context
    CLASS-DATA gv_rap_test_active TYPE abap_bool.

    "Private one-shot fault injection for isolated RAP tests
    CLASS-DATA:
      gv_rap_test_fail_log  TYPE abap_bool,
      gv_rap_test_fault_hit TYPE abap_bool.

ENDCLASS.



CLASS zcl_einv_rcm_result_tx IMPLEMENTATION.


  METHOD persist_mock.

    CLEAR rs_result.

    "--------------------------------------------------
    " STEP 01 - Simulation safety restriction
    "--------------------------------------------------
    IF is_request-processingmode <> 'T'
       OR is_request-requeststatus <> 'SIMULATED'
       OR is_request-attemptcount <> 0.

      rs_result-message = 'Only simulation requests are permitted.'.
      RETURN.

    ENDIF.

    IF is_request-companycode <> '1000'
       OR is_request-accountingdocument <> '5100000040'
       OR is_request-fiscalyear <> '2026'
       OR is_request-documenttype <> 'RE'.

      rs_result-message = 'Document not permitted for simulation.'.
      RETURN.

    ENDIF.

    "--------------------------------------------------
    " STEP 02 - Validate prepared mapping
    "--------------------------------------------------
    IF is_mapping-valid <> abap_true
       OR is_mapping-has_log <> abap_true
       OR is_mapping-log_row IS INITIAL.

      rs_result-message = 'Result mapping is invalid.'.
      RETURN.

    ENDIF.

    "--------------------------------------------------
    " STEP 03 - Validate log document identity
    "--------------------------------------------------
    IF is_mapping-log_row-bukrs <> is_request-companycode
       OR is_mapping-log_row-docno <> is_request-accountingdocument
       OR is_mapping-log_row-doc_year <> is_request-fiscalyear
       OR is_mapping-log_row-doc_type <> is_request-documenttype
       OR is_mapping-log_row-method <> 'MOCK_GENERATE_IRN'
       OR is_mapping-log_row-message IS INITIAL.

      rs_result-message = 'Log document identity mismatch.'.
      RETURN.

    ENDIF.

    "--------------------------------------------------
    " STEP 04 - Validate outcome-specific mapping
    "--------------------------------------------------
    CASE is_mapping-outcome.

      WHEN 'S'.

        IF is_mapping-has_irn <> abap_true
           OR is_mapping-irn_row IS INITIAL
           OR is_mapping-log_row-status <> 'MOCK_SUCCESS'
           OR is_mapping-irn_row-irn_status <> 'ACT'
           OR is_mapping-irn_row-ernam <> 'MOCK_TEST'
           OR strlen( is_mapping-irn_row-irn ) <> 64.

          rs_result-message = 'Successful result mapping is invalid.'.
          RETURN.

        ENDIF.

        IF is_mapping-irn_row-bukrs <> is_request-companycode
           OR is_mapping-irn_row-docno <> is_request-accountingdocument
           OR is_mapping-irn_row-doc_year <> is_request-fiscalyear
           OR is_mapping-irn_row-doc_type <> is_request-documenttype
           OR is_mapping-irn_row-odn <> is_request-selfinvoicenumber
           OR is_mapping-irn_row-bupla <> is_request-businessplace
           OR is_mapping-irn_row-odn_date <> is_request-selfinvoicedate.

          rs_result-message = 'IRN document identity mismatch.'.
          RETURN.

        ENDIF.

      WHEN 'E'.

        IF is_mapping-has_irn = abap_true
           OR is_mapping-irn_row IS NOT INITIAL
           OR is_mapping-log_row-status <> 'MOCK_REJECTED'.

          rs_result-message = 'Rejected result mapping is invalid.'.
          RETURN.

        ENDIF.

      WHEN 'U'.

        IF is_mapping-has_irn = abap_true
           OR is_mapping-irn_row IS NOT INITIAL
           OR is_mapping-log_row-status <> 'MOCK_UNKNOWN'.

          rs_result-message = 'Unknown result mapping is invalid.'.
          RETURN.

        ENDIF.

      WHEN OTHERS.

        rs_result-message = 'Unsupported response outcome.'.
        RETURN.

    ENDCASE.

    "--------------------------------------------------
    " STEP 05 - Prevent duplicate IRN records
    "--------------------------------------------------
    SELECT COUNT( * )
      FROM zei_invrefnum
      WHERE bukrs    = @is_request-companycode
        AND docno    = @is_request-accountingdocument
        AND doc_year = @is_request-fiscalyear
        AND doc_type = @is_request-documenttype
      INTO @DATA(lv_irn_count).

    IF lv_irn_count > 0.

      rs_result-message = 'Existing IRN record found.'.
      RETURN.

    ENDIF.

    "--------------------------------------------------
    " STEP 06 - Prevent duplicate processing log
    "--------------------------------------------------
    SELECT COUNT( * )
      FROM ztsd_ei_log
      WHERE bukrs    = @is_request-companycode
        AND docno    = @is_request-accountingdocument
        AND doc_year = @is_request-fiscalyear
        AND doc_type = @is_request-documenttype
      INTO @DATA(lv_log_count).

    IF lv_log_count > 0.

      rs_result-message = 'Existing processing log found.'.
      RETURN.

    ENDIF.

    "--------------------------------------------------
    " STEP 07 - Execute database writer
    "--------------------------------------------------
    rs_result = write_rows(
      is_mapping = is_mapping
    ).

  ENDMETHOD.


  METHOD write_rows.

    DATA:
      ls_irn TYPE zei_invrefnum,
      ls_log TYPE ztsd_ei_log.

    CLEAR rs_result.

    "Any failure requires transaction owner rollback.
    rs_result-rollback_required = abap_true.

    DATA(lv_rap_dispatch_write) = xsdbool(
      gv_rap_dispatch = abap_true
      AND gv_result_ready = abap_true
      AND is_mapping = gs_worker_mapping
    ).

    TRY.
        IF lv_rap_dispatch_write = abap_true
           AND processing_log_matches( is_request = gs_worker_final ) <> abap_true.
          rs_result-message = 'Processing log changed before the RAP save.'.
          RETURN.
        ENDIF.

        "----------------------------------------------
        " STEP 01 - Insert IRN when applicable
        "----------------------------------------------
        IF is_mapping-has_irn = abap_true.

          ls_irn = is_mapping-irn_row.

          INSERT zei_invrefnum FROM @ls_irn.

          IF sy-subrc <> 0.

            rs_result-message = 'IRN insertion failed.'.
            RETURN.

          ENDIF.

          rs_result-irn_written = abap_true.

        ENDIF.

        "Private fault injection after an actual isolated IRN write.
        "No log is inserted and no validation is bypassed.
        IF gv_rap_test_fail_log = abap_true
           AND gv_rap_test_active = abap_true
           AND rs_result-irn_written = abap_true
           AND gs_worker_final-requeststatus = 'SUCCESS'
           AND is_mapping = gs_worker_mapping
           AND is_rap_transition_enabled(
                 is_request = gs_worker_final ) = abap_true.

          gv_rap_test_fail_log  = abap_false.
          gv_rap_test_fault_hit = abap_true.

          rs_result-success           = abap_false.
          rs_result-log_written       = abap_false.
          rs_result-rollback_required = abap_true.
          rs_result-message =
            'Unit test: simulated processing log insertion failure.'.

          RETURN.

        ENDIF.

        "----------------------------------------------
        " STEP 02 - Insert processing log
        "----------------------------------------------
        IF lv_rap_dispatch_write = abap_true AND gs_recovery_log IS NOT INITIAL.
          ls_log = gs_recovery_log.
          ls_log-message = is_mapping-log_row-message.
          UPDATE ztsd_ei_log FROM @ls_log.
        ELSE.
          ls_log = is_mapping-log_row.
          INSERT ztsd_ei_log FROM @ls_log.
        ENDIF.

        IF sy-subrc <> 0 OR sy-dbcnt <> 1.
          rs_result-message = 'Processing log persistence failed.'.
          RETURN.
        ENDIF.

        rs_result-log_written = abap_true.

        "----------------------------------------------
        " STEP 03 - Database operations successful
        "----------------------------------------------
        rs_result-success           = abap_true.
        rs_result-rollback_required = abap_false.
        rs_result-message           =
          'Result database operations successful.'.

      CATCH cx_sy_open_sql_db INTO DATA(lx_sql).

        rs_result-success           = abap_false.
        rs_result-rollback_required = abap_true.
        rs_result-message           =
          |Database error: { lx_sql->get_text( ) }|.

    ENDTRY.

    "No COMMIT, ROLLBACK or HTTP execution.
    "Transaction completion belongs to the caller.

  ENDMETHOD.


  METHOD on_rap_save.

    "--------------------------------------------------
    " Completed simulation test path
    "--------------------------------------------------
    IF is_request-requeststatus = 'SIM_SUCCESS'
       OR is_request-requeststatus = 'SIM_REJECTED'
       OR is_request-requeststatus = 'SIM_UNKNOWN'.

      ASSERT go_test_sink IS BOUND.

      READ TABLE gt_completions
        WITH TABLE KEY
          company_code        = is_request-companycode
          accounting_document = is_request-accountingdocument
          fiscal_year         = is_request-fiscalyear
          document_type       = is_request-documenttype
        ASSIGNING FIELD-SYMBOL(<completion>).

      ASSERT sy-subrc = 0.
      ASSERT <completion>-request = is_request.
      ASSERT <completion>-json_payload IS NOT INITIAL.
      ASSERT <completion>-dispatched = abap_false.

      <completion>-dispatched = abap_true.

      go_test_sink->on_save(
        is_request = is_request
      ).

      RETURN.

    ENDIF.

    "--------------------------------------------------
    " Synthetic combined-save test path
    "--------------------------------------------------
    IF go_test_sink IS NOT BOUND.
      RETURN.
    ENDIF.

    IF is_request-companycode <> 'TST0'
       OR is_request-accountingdocument <> '9999999999'
       OR is_request-fiscalyear <> '2099'
       OR is_request-documenttype <> 'RE'
       OR is_request-processingmode <> 'T'
       OR is_request-requeststatus <> 'SIMULATED'
       OR is_request-attemptcount <> 0.

      RETURN.

    ENDIF.

    go_test_sink->on_save(
      is_request = is_request
    ).

  ENDMETHOD.


  METHOD remember_completion.

    rv_registered = abap_false.

    "--------------------------------------------------
    " STEP 01 - Isolated simulation tests only
    "--------------------------------------------------
    IF go_test_sink IS NOT BOUND.
      RETURN.
    ENDIF.

    IF is_request-companycode <> '1000'
       OR is_request-accountingdocument <> '5100000040'
       OR is_request-fiscalyear <> '2026'
       OR is_request-documenttype <> 'RE'
       OR is_request-processingmode <> 'T'
       OR is_request-attemptcount <> 1
       OR iv_json IS INITIAL
       OR is_mapping-valid <> abap_true
       OR is_mapping-has_log <> abap_true.

      RETURN.

    ENDIF.

    "--------------------------------------------------
    " STEP 02 - Validate log identity
    "--------------------------------------------------
    IF is_mapping-log_row-bukrs <> is_request-companycode
       OR is_mapping-log_row-docno <> is_request-accountingdocument
       OR is_mapping-log_row-doc_year <> is_request-fiscalyear
       OR is_mapping-log_row-doc_type <> is_request-documenttype
       OR is_mapping-log_row-method <> 'MOCK_GENERATE_IRN'
       OR is_mapping-log_row-message IS INITIAL.

      RETURN.

    ENDIF.

    "--------------------------------------------------
    " STEP 03 - Validate outcome
    "--------------------------------------------------
    CASE is_mapping-outcome.

      WHEN 'S'.

        IF is_request-requeststatus <> 'SIM_SUCCESS'
           OR is_mapping-log_row-status <> 'MOCK_SUCCESS'
           OR is_mapping-has_irn <> abap_true
           OR is_mapping-irn_row IS INITIAL.

          RETURN.

        ENDIF.

        IF is_mapping-irn_row-bukrs <> is_request-companycode
           OR is_mapping-irn_row-docno <> is_request-accountingdocument
           OR is_mapping-irn_row-doc_year <> is_request-fiscalyear
           OR is_mapping-irn_row-doc_type <> is_request-documenttype
           OR is_mapping-irn_row-bupla <> is_request-businessplace
           OR is_mapping-irn_row-odn <> is_request-selfinvoicenumber
           OR is_mapping-irn_row-odn_date <> is_request-selfinvoicedate
           OR is_mapping-irn_row-irn_status <> 'ACT'
           OR is_mapping-irn_row-ernam <> 'MOCK_TEST'
           OR strlen( is_mapping-irn_row-irn ) <> 64
           OR is_mapping-irn_row-ack_no IS INITIAL
           OR is_mapping-irn_row-ack_date IS INITIAL
           OR is_mapping-irn_row-signed_inv IS INITIAL
           OR is_mapping-irn_row-signed_qrcode IS INITIAL.

          RETURN.

        ENDIF.

      WHEN 'E'.

        IF is_request-requeststatus <> 'SIM_REJECTED'
           OR is_mapping-log_row-status <> 'MOCK_REJECTED'
           OR is_mapping-has_irn <> abap_false
           OR is_mapping-irn_row IS NOT INITIAL.

          RETURN.

        ENDIF.

      WHEN 'U'.

        IF is_request-requeststatus <> 'SIM_UNKNOWN'
           OR is_mapping-log_row-status <> 'MOCK_UNKNOWN'
           OR is_mapping-has_irn <> abap_false
           OR is_mapping-irn_row IS NOT INITIAL.

          RETURN.

        ENDIF.

      WHEN OTHERS.

        RETURN.

    ENDCASE.

    "--------------------------------------------------
    " STEP 04 - Register simulation completion
    "--------------------------------------------------
    INSERT VALUE #(
      company_code        = is_request-companycode
      accounting_document = is_request-accountingdocument
      fiscal_year         = is_request-fiscalyear
      document_type       = is_request-documenttype
      request             = is_request
      json_payload        = iv_json
      mapping             = is_mapping
      dispatched          = abap_false
    ) INTO TABLE gt_completions.

    rv_registered = xsdbool( sy-subrc = 0 ).

  ENDMETHOD.


  METHOD is_completion_allowed.

    rv_allowed = abap_false.

    "--------------------------------------------------
    " STEP 01 - Private simulation test adapter
    "--------------------------------------------------
    IF go_test_sink IS NOT BOUND.
      RETURN.
    ENDIF.

    "--------------------------------------------------
    " STEP 02 - Read prepared completion
    "--------------------------------------------------
    READ TABLE gt_completions
      WITH TABLE KEY
        company_code        = is_request-companycode
        accounting_document = is_request-accountingdocument
        fiscal_year         = is_request-fiscalyear
        document_type       = is_request-documenttype
      INTO DATA(ls_completion).

    IF sy-subrc <> 0.
      RETURN.
    ENDIF.

    "--------------------------------------------------
    " STEP 03 - Validate request and payload
    "--------------------------------------------------
    IF ls_completion-request <> is_request
       OR ls_completion-json_payload <> iv_json
       OR iv_json IS INITIAL
       OR ls_completion-dispatched = abap_true.

      RETURN.

    ENDIF.

    "--------------------------------------------------
    " STEP 04 - Prevent duplicate IRN persistence
    "--------------------------------------------------
    SELECT COUNT( * )
      FROM zei_invrefnum
      WHERE bukrs    = @is_request-companycode
        AND docno    = @is_request-accountingdocument
        AND doc_year = @is_request-fiscalyear
        AND doc_type = @is_request-documenttype
      INTO @DATA(lv_irn_count).

    IF lv_irn_count <> 0.
      RETURN.
    ENDIF.

    "--------------------------------------------------
    " STEP 05 - Prevent duplicate log persistence
    "--------------------------------------------------
    SELECT COUNT( * )
      FROM ztsd_ei_log
      WHERE bukrs    = @is_request-companycode
        AND docno    = @is_request-accountingdocument
        AND doc_year = @is_request-fiscalyear
        AND doc_type = @is_request-documenttype
      INTO @DATA(lv_log_count).

    IF lv_log_count <> 0.
      RETURN.
    ENDIF.

    rv_allowed = abap_true.

  ENDMETHOD.


  METHOD clear_completions.

    CLEAR gt_completions.

  ENDMETHOD.


  METHOD run_productive.

    CLEAR rs_result.

    "Standalone processing is intentionally disabled.
    "Productive RCM IRN generation must use the approved
    "invoice RAP action sequence.

    rs_result-request_status = 'BLOCKED'.

    rs_result-message =
      'Standalone IRN processing is disabled.'.

  ENDMETHOD.


  METHOD is_claim_owner.

    rv_allowed = xsdbool(
          gv_worker_running = abap_true
      AND gv_claim_pending = abap_true
      AND go_test_sink IS NOT BOUND
      AND gs_worker_key-companycode = is_request-companycode
      AND gs_worker_key-accountingdocument =
            is_request-accountingdocument
      AND gs_worker_key-fiscalyear = is_request-fiscalyear
      AND gs_worker_key-documenttype = is_request-documenttype
    ).

    IF rv_allowed = abap_true.
      RETURN.
    ENDIF.

    rv_allowed = xsdbool(
      is_rap_claim_enabled( ) = abap_true
      AND is_request-requeststatus = 'QUEUED'
      AND is_request-attemptcount = 0
      AND matches_rap_claim_context(
            is_request = is_request
            iv_phase   = gc_rap_claim_action
          ) = abap_true
    ).

  ENDMETHOD.


  METHOD authorize_claim_action.

    rv_allowed = is_claim_owner( is_request = is_request ).

    IF rv_allowed = abap_true AND gv_worker_running = abap_false.
      gs_rap_claim-phase = gc_rap_claim_consumed.
    ENDIF.

  ENDMETHOD.


  METHOD claim_from_invoice.

    IF zbp_i_billing_inv_rcm=>consume_claim_scope(
         im_bukrs = im_bukrs
         im_docno = im_docno
         im_year  = im_year
         im_type  = im_type
       ) <> abap_true.
      rs_result-outcome = 'UNTRUSTED_CALL'.
      rs_result-message = 'The invoice claim call has no valid caller scope.'.
      RETURN.
    ENDIF.

    rs_result = stage_rap_claim(
      im_bukrs = im_bukrs
      im_docno = im_docno
      im_year  = im_year
      im_type  = im_type
    ).

  ENDMETHOD.


  METHOD dispatch_from_invoice.

    DATA lv_purpose TYPE c LENGTH 1.
    lv_purpose = COND #( WHEN iv_recovery = abap_true THEN 'R' ELSE 'D' ).

    IF zbp_i_billing_inv_rcm=>consume_claim_scope(
         im_bukrs = im_bukrs
         im_docno = im_docno
         im_year = im_year
         im_type = im_type
         iv_purpose = lv_purpose
       ) <> abap_true.
      rs_result-message = 'The invoice submission has no valid caller scope.'.
      RETURN.
    ENDIF.

    rs_result = stage_rap_dispatch(
      im_bukrs = im_bukrs
      im_docno = im_docno
      im_year = im_year
      im_type = im_type
      iv_recovery = iv_recovery
    ).

  ENDMETHOD.


  METHOD stage_rap_dispatch.

        "Controlled sandbox generation dispatch restriction
    IF iv_recovery = abap_true
       OR zcl_einv_rcm_request=>is_sandbox_generation_allowed(
            im_bukrs = im_bukrs
            im_docno = im_docno
            im_year  = im_year
            im_type  = im_type
          ) <> abap_true.

      rs_result-message =
        'Only designated sandbox initial dispatch is permitted.'.

      RETURN.

    ENDIF.

    IF is_rap_claim_enabled( ) <> abap_true
       OR gs_rap_claim-phase IS NOT INITIAL.
      rs_result-message = 'Productive RAP submission is unavailable.'.
      RETURN.
    ENDIF.

    IF im_bukrs IS INITIAL OR im_docno IS INITIAL OR im_year IS INITIAL
              OR ( im_type <> 'RE'
            AND im_type <> 'VI'
            AND im_type <> 'RR'
            AND im_type <> 'VN' ).
      rs_result-message = 'Invalid productive document identity.'.
      RETURN.
    ENDIF.

    TRY.
        SET LOCKS OF zi_einv_rcm_req
          ENTITY rcmrequest
          FROM VALUE #(
            (
              companycode = im_bukrs
              accountingdocument = im_docno
              fiscalyear = im_year
              documenttype = im_type
            )
          )
          FAILED DATA(ls_lock_failed)
          REPORTED DATA(ls_lock_reported).

        IF ls_lock_failed IS NOT INITIAL.
          rs_result-message = 'Unable to lock the productive RCM request.'.
          RETURN.
        ENDIF.

        SELECT SINGLE *
          FROM zi_einv_rcm_req
          WHERE companycode = @im_bukrs
            AND accountingdocument = @im_docno
            AND fiscalyear = @im_year
            AND documenttype = @im_type
          INTO @DATA(ls_request).

        DATA(lv_user) = cl_abap_context_info=>get_user_technical_name( ).

        IF ls_request IS INITIAL OR ls_request-processingmode <> 'P'
           OR ls_request-attemptcount <> 1 OR lv_user IS INITIAL
           OR ls_request-createdby <> lv_user.
          rs_result-message = 'No matching productive claim is available for this user.'.
          RETURN.
        ENDIF.

        SELECT *
          FROM ztsd_ei_log
          WHERE bukrs = @im_bukrs
            AND docno = @im_docno
            AND doc_year = @im_year
            AND doc_type = @im_type
          INTO TABLE @DATA(lt_log) UP TO 2 ROWS.

        IF ls_request-requeststatus = 'SUCCESS'.
          IF has_verified_saved_irn( is_request = ls_request it_log = lt_log )
               = abap_true.
            rs_result-already_saved = abap_true.
            rs_result-request_status = 'SUCCESS'.
            rs_result-message = 'A verified IRN already exists in SAP.'.
          ELSE.
            rs_result-message = 'The saved generation result requires reconciliation.'.
          ENDIF.
          RETURN.
        ENDIF.

        IF ls_request-requeststatus <> 'PROCESSING'
           AND ( iv_recovery <> abap_true OR ls_request-requeststatus <> 'UNKNOWN' ).
          rs_result-message = 'The committed request is unavailable for this action.'.
          RETURN.
        ENDIF.

        "Independent backend recovery safety restriction.
        IF iv_recovery = abap_true
           AND gc_recovery_contract_verified <> abap_true.

          rs_result-message =
            'IRN recovery is disabled. Provider contract verification pending.'.

          RETURN.

        ENDIF.

        "Independent normal dispatch safety restriction.
        IF iv_recovery = abap_false
           AND gc_dispatch_contract_verified <> abap_true.

          rs_result-message =
            'IRN dispatch is disabled. Provider contract verification pending.'.

          RETURN.

        ENDIF.

        DATA ls_evidence TYPE ztsd_ei_log.
        DATA lv_audit TYPE string.

        IF iv_recovery = abap_true.
          DATA(lv_date) = cl_abap_context_info=>get_system_date( ).
          DATA(lv_time) = cl_abap_context_info=>get_system_time( ).
          lv_audit = |[RECOVER_IRN { lv_user } { lv_date DATE = ISO } { lv_time TIME = ISO }]|.
        ENDIF.

        IF ls_request-requeststatus = 'UNKNOWN'.
          IF lines( lt_log ) <> 1
             OR lt_log[ 1 ]-method <> 'GENERATE_IRN'
             OR lt_log[ 1 ]-status <> 'IRN Outcome Unknown'
             OR lt_log[ 1 ]-message IS INITIAL.
            rs_result-message = 'The original unknown outcome evidence is inconsistent.'.
            RETURN.
          ENDIF.

          ls_evidence = lt_log[ 1 ].
          DATA(lv_preview) = |{ ls_evidence-message } { lv_audit } SUCCESS|.
          DATA(lv_log_message) = ls_evidence-message.
          lv_log_message = lv_preview.
          IF CONV string( lv_log_message ) <> lv_preview.
            rs_result-message = 'The existing log cannot retain the full recovery evidence.'.
            RETURN.
          ENDIF.
        ELSEIF lt_log IS NOT INITIAL.
          rs_result-message = 'An existing processing log requires reconciliation.'.
          RETURN.
        ENDIF.

        SELECT SINGLE einv_json
          FROM ztsd_einv_json
          WHERE bukrs = @im_bukrs
            AND docno = @im_docno
            AND doc_year = @im_year
            AND doc_type = @im_type
          INTO @DATA(lv_json).

        IF sy-subrc <> 0 OR lv_json IS INITIAL
           OR zcl_einv_rcm_request=>is_productive_state_allowed(
                is_request = ls_request
                iv_json = lv_json
                iv_dispatch = abap_true
              ) <> abap_true.
          rs_result-message = 'The committed payload or RCM eligibility could not be verified.'.
          RETURN.
        ENDIF.

        gv_worker_running = abap_true.
        gv_rap_dispatch = abap_true.
        gs_worker_before = ls_request.
        gv_worker_json = lv_json.
        gs_recovery_log = ls_evidence.
        gv_recovery_audit = lv_audit.

        DATA(lo_rcm) = NEW zcl_einv_rcm( ).
        DATA(ls_http) = lo_rcm->submit_irn_http(
          im_bukrs = im_bukrs
          im_docno = im_docno
          im_year = im_year
          im_type = im_type
          iv_expected_json = lv_json
          iv_recovery = iv_recovery
        ).

        IF prepare_rap_result( is_http = ls_http iv_recovery = iv_recovery )
             <> abap_true.
          clear_rap_dispatch_context( ).
          rs_result-message = 'The provider outcome requires reconciliation.'.
          RETURN.
        ENDIF.

        MODIFY ENTITIES OF zi_einv_rcm_req
          ENTITY rcmrequest
          EXECUTE completesubmission
          FROM VALUE #(
            (
              companycode = im_bukrs
              accountingdocument = im_docno
              fiscalyear = im_year
              documenttype = im_type
            )
          )
          FAILED DATA(ls_failed)
          REPORTED DATA(ls_reported).

        IF ls_failed IS NOT INITIAL.
          clear_rap_dispatch_context( ).
          rs_result-message = 'Result staging failed. Reconcile before any recovery.'.
          RETURN.
        ENDIF.

        rs_result-result_staged = abap_true.
        rs_result-request_status = gs_worker_final-requeststatus.
        rs_result-message = gs_worker_mapping-message.

      CATCH cx_root.
        clear_rap_dispatch_context( ).
        rs_result-message = 'Submission could not be confirmed. Reconciliation is required.'.
    ENDTRY.

  ENDMETHOD.


  METHOD prepare_rap_result.

    gs_worker_final = gs_worker_before.
    gs_worker_final-changeddate = cl_abap_context_info=>get_system_date( ).
    gs_worker_final-changedtime = cl_abap_context_info=>get_system_time( ).

    IF is_http-post_attempted = abap_true.
      DATA(ls_mapping_request) = gs_worker_before.
      ls_mapping_request-requeststatus = 'PROCESSING'.
      gs_worker_mapping = zcl_einv_rcm_result_map=>map_provider_response(
        is_request = ls_mapping_request
        is_http = is_http
      ).

      IF gs_worker_mapping-outcome = 'S'.
        SELECT COUNT( * )
          FROM zei_invrefnum
          WHERE irn = @gs_worker_mapping-irn_row-irn
          INTO @DATA(lv_irn_count).
        IF lv_irn_count <> 0.
          CLEAR gs_worker_mapping.
        ENDIF.
      ENDIF.
    ENDIF.

    DATA(lv_status) = get_prod_mapping_status(
      is_request = gs_worker_before
      is_mapping = gs_worker_mapping
    ).

    IF lv_status IS INITIAL OR lv_status = 'PREP_ERROR'
       OR ( iv_recovery = abap_true AND lv_status <> 'SUCCESS' ).
      CLEAR gs_worker_mapping.
      gs_worker_mapping = VALUE #(
        valid = abap_true
        has_log = abap_true
        log_row = VALUE #(
          bukrs = gs_worker_before-companycode
          docno = gs_worker_before-accountingdocument
          doc_year = gs_worker_before-fiscalyear
          doc_type = gs_worker_before-documenttype
          method = 'GENERATE_IRN'
          erdat = gs_worker_final-changeddate
          uzeit = gs_worker_final-changedtime
        )
      ).

      IF is_http-post_attempted = abap_true OR iv_recovery = abap_true.
        gs_worker_mapping-outcome = 'U'.
        gs_worker_mapping-log_row-status = 'IRN Outcome Unknown'.
        gs_worker_mapping-message = 'IRN outcome unconfirmed. Reconciliation is required.'.
      ELSE.
        gs_worker_mapping-outcome = 'E'.
        gs_worker_mapping-log_row-status = 'IRN Preparation Failed'.
        gs_worker_mapping-message = 'IRN submission preparation failed before POST.'.
      ENDIF.
      gs_worker_mapping-log_row-message = gs_worker_mapping-message.
      lv_status = get_prod_mapping_status(
        is_request = gs_worker_before
        is_mapping = gs_worker_mapping
      ).
    ENDIF.

    IF lv_status IS INITIAL.
      RETURN.
    ENDIF.

    IF iv_recovery = abap_true.
      IF gs_recovery_log IS INITIAL.
        gs_worker_mapping-log_row-message = |{ gv_recovery_audit } { lv_status }|.
      ELSE.
        DATA(lv_evidence) = |{ gs_recovery_log-message } { gv_recovery_audit } { lv_status }|.
        gs_worker_mapping-log_row-message = lv_evidence.
        IF CONV string( gs_worker_mapping-log_row-message ) <> lv_evidence.
          RETURN.
        ENDIF.
      ENDIF.
    ENDIF.

    gs_worker_final-requeststatus = lv_status.
    gs_worker_mapping-log_row-erdat = gs_worker_final-changeddate.
    gs_worker_mapping-log_row-uzeit = gs_worker_final-changedtime.
    gv_result_ready = abap_true.
    gv_result_written = abap_false.
    rv_ready = abap_true.

  ENDMETHOD.


  METHOD has_verified_saved_irn.

    IF lines( it_log ) <> 1.
      RETURN.
    ENDIF.

    SELECT *
      FROM zei_invrefnum
      WHERE bukrs = @is_request-companycode
        AND docno = @is_request-accountingdocument
        AND doc_year = @is_request-fiscalyear
        AND doc_type = @is_request-documenttype
      INTO TABLE @DATA(lt_irn) UP TO 2 ROWS.

    IF lines( lt_irn ) <> 1.
      RETURN.
    ENDIF.

    DATA ls_log TYPE ztsd_ei_log.
    ls_log = it_log[ 1 ].

    "The retained UNKNOWN row carries the append-only recovery resolution.
    IF ls_log-status = 'IRN Outcome Unknown'
       AND ls_log-message CP '*[RECOVER_IRN *] SUCCESS'.
      ls_log-status = 'IRN Generated Successfully'.
    ENDIF.

    rv_found = xsdbool(
      get_prod_mapping_status(
        is_request = is_request
        is_mapping = VALUE #(
          valid = abap_true
          outcome = 'S'
          has_log = abap_true
          has_irn = abap_true
          message = 'Read existing IRN.'
          log_row = ls_log
          irn_row = lt_irn[ 1 ]
        )
      ) = 'SUCCESS'
    ).

  ENDMETHOD.


  METHOD processing_log_matches.

    SELECT *
      FROM ztsd_ei_log
      WHERE bukrs = @is_request-companycode
        AND docno = @is_request-accountingdocument
        AND doc_year = @is_request-fiscalyear
        AND doc_type = @is_request-documenttype
      INTO TABLE @DATA(lt_log) UP TO 2 ROWS.

    IF gs_recovery_log IS INITIAL.
      rv_allowed = xsdbool( lt_log IS INITIAL ).
    ELSE.
      rv_allowed = xsdbool(
        gv_rap_dispatch = abap_true
        AND lines( lt_log ) = 1
        AND lt_log[ 1 ] = gs_recovery_log
      ).
    ENDIF.

  ENDMETHOD.


  METHOD clear_rap_dispatch_context.

    IF gv_rap_dispatch = abap_true.
      clear_worker_context( ).
    ENDIF.

  ENDMETHOD.


  METHOD stage_rap_claim.

        "Controlled sandbox generation claim restriction
    IF zcl_einv_rcm_request=>is_sandbox_generation_allowed(
         im_bukrs = im_bukrs
         im_docno = im_docno
         im_year  = im_year
         im_type  = im_type
       ) <> abap_true.

      rs_result-outcome = 'BLOCKED'.

      rs_result-message =
        'Only designated sandbox claims are permitted.'.

      RETURN.

    ENDIF.

    IF is_rap_claim_enabled( ) <> abap_true.
      rs_result-outcome = 'BLOCKED'.
      rs_result-message = 'Productive RAP claim is unavailable.'.
      RETURN.
    ENDIF.

    IF gs_rap_claim-phase IS NOT INITIAL.
      rs_result-outcome = 'CONTEXT_ACTIVE'.
      rs_result-message = 'A RAP claim is already active in this transaction.'.
      RETURN.
    ENDIF.

    IF im_bukrs IS INITIAL
       OR im_docno IS INITIAL
       OR im_year IS INITIAL
              OR ( im_type <> 'RE'
            AND im_type <> 'VI'
            AND im_type <> 'RR'
            AND im_type <> 'VN' ).
      rs_result-outcome = 'INVALID_KEY'.
      rs_result-message = 'Invalid productive document identity.'.
      RETURN.
    ENDIF.

    TRY.
        SELECT SINGLE created_by
          FROM zteinv_rcm_req
          WHERE bukrs         = @im_bukrs
            AND docno         = @im_docno
            AND doc_year      = @im_year
            AND doc_type      = @im_type
            AND proc_mode     = 'P'
            AND req_status    = 'QUEUED'
            AND attempt_count = 0
          INTO @DATA(lv_created_by).

        IF sy-subrc <> 0.
          rs_result-outcome = 'NOT_QUEUED'.
          rs_result-message = 'No committed queued request is available to claim.'.
          RETURN.
        ENDIF.

        DATA(lv_user) = cl_abap_context_info=>get_user_technical_name( ).

        IF lv_user IS INITIAL OR lv_created_by <> lv_user.
          rs_result-outcome = 'WRONG_OWNER'.
          rs_result-message = 'The current user cannot claim this request.'.
          RETURN.
        ENDIF.

        gs_rap_claim = VALUE #(
          phase              = gc_rap_claim_action
          client             = sy-mandt
          companycode        = im_bukrs
          accountingdocument = im_docno
          fiscalyear         = im_year
          documenttype       = im_type
          created_by         = lv_created_by
        ).

        MODIFY ENTITIES OF zi_einv_rcm_req
          ENTITY rcmrequest
          EXECUTE claimforsubmission
          FROM VALUE #(
            (
              companycode        = im_bukrs
              accountingdocument = im_docno
              fiscalyear         = im_year
              documenttype       = im_type
            )
          )
          FAILED DATA(ls_failed)
          REPORTED DATA(ls_reported).

        IF ls_failed IS NOT INITIAL.
          clear_rap_claim_context( ).

          rs_result-outcome = 'REJECTED'.
          rs_result-message = 'The processing claim was rejected.'.

          LOOP AT ls_failed-rcmrequest INTO DATA(ls_failed_request).
            IF ls_failed_request-%fail-cause = if_abap_behv=>cause-locked.
              rs_result-outcome = 'LOCKED'.
              rs_result-message = 'The request is locked by another transaction.'.
              RETURN.
            ENDIF.
          ENDLOOP.

          LOOP AT ls_reported-rcmrequest INTO DATA(ls_report).
            IF ls_report-%msg IS BOUND
               AND ls_report-%msg->m_severity =
                     if_abap_behv_message=>severity-error.
              rs_result-message = ls_report-%msg->if_message~get_text( ).
              EXIT.
            ENDIF.
          ENDLOOP.

          RETURN.
        ENDIF.

        IF gs_rap_claim-phase <> gc_rap_claim_consumed.
          clear_rap_claim_context( ).
          rs_result-outcome = 'TECHNICAL_ERROR'.
          rs_result-message = 'Claim ownership was not consumed by the request action.'.
          RETURN.
        ENDIF.

        gs_rap_claim-phase = gc_rap_claim_save.

        rs_result-claim_staged = abap_true.
        rs_result-outcome = 'STAGED'.
        rs_result-message = 'Processing claim staged for RAP save.'.

      CATCH cx_root.
        clear_rap_claim_context( ).
        rs_result-claim_staged = abap_false.
        rs_result-outcome = 'TECHNICAL_ERROR'.
        rs_result-message = 'The processing claim could not be staged.'.
    ENDTRY.

  ENDMETHOD.


  METHOD is_rap_claim_enabled.

    rv_enabled = xsdbool(

      zcl_einv_rcm_request=>is_productive_enabled( ) = abap_true

      AND zcl_einv_rcm=>is_live_irn_enabled( ) = abap_true

      AND gc_dispatch_contract_verified = abap_true

      AND gv_worker_running = abap_false

      AND gv_rap_test_active = abap_false

      AND go_test_sink IS NOT BOUND

    ).

  ENDMETHOD.


  METHOD matches_rap_claim_context.

    rv_allowed = xsdbool(
      gs_rap_claim-phase IS NOT INITIAL
      AND gs_rap_claim-phase = iv_phase
      AND gs_rap_claim-client = sy-mandt
      AND gs_rap_claim-companycode = is_request-companycode
      AND gs_rap_claim-accountingdocument = is_request-accountingdocument
      AND gs_rap_claim-fiscalyear = is_request-fiscalyear
      AND gs_rap_claim-documenttype = is_request-documenttype
      AND gs_rap_claim-created_by IS NOT INITIAL
      AND gs_rap_claim-created_by = is_request-createdby
      AND gs_rap_claim-created_by =
            cl_abap_context_info=>get_user_technical_name( )
      AND is_request-processingmode = 'P'
    ).

  ENDMETHOD.


  METHOD is_claim_save_owner.

    rv_allowed = abap_false.

    IF is_request-processingmode <> 'P'
       OR is_request-requeststatus <> 'PROCESSING'
       OR is_request-attemptcount <> 1.
      RETURN.
    ENDIF.

    IF gv_worker_running = abap_true.
      IF gv_rap_dispatch = abap_true.
        RETURN.
      ENDIF.
      "The standalone worker closes its action flag before RAP save.
      rv_allowed = xsdbool(
        gv_claim_pending = abap_false
        AND go_test_sink IS NOT BOUND
        AND gs_worker_key-companycode = is_request-companycode
        AND gs_worker_key-accountingdocument =
              is_request-accountingdocument
        AND gs_worker_key-fiscalyear = is_request-fiscalyear
        AND gs_worker_key-documenttype = is_request-documenttype
        AND is_rap_transition_enabled(
              is_request = is_request
            ) = abap_true
      ).
      RETURN.
    ENDIF.

    rv_allowed = xsdbool(
      is_rap_claim_enabled( ) = abap_true
      AND matches_rap_claim_context(
            is_request = is_request
            iv_phase   = gc_rap_claim_save
          ) = abap_true
    ).

  ENDMETHOD.


  METHOD clear_rap_claim_context.

    CLEAR gs_rap_claim.

  ENDMETHOD.


  METHOD get_prod_target.

    CLEAR rs_request.

    "--------------------------------------------------
    " STEP 01 - Validate productive worker context
    "--------------------------------------------------
    IF is_rap_transition_enabled(
     is_request = is_request
   ) <> abap_true
   OR gv_worker_running <> abap_true
   OR gv_result_ready <> abap_true
   OR gv_result_written = abap_true
   OR go_test_sink IS BOUND.

      RETURN.

    ENDIF.

    "--------------------------------------------------
    " STEP 02 - Validate request before-image
    "--------------------------------------------------
    IF is_request <> gs_worker_before.
      RETURN.
    ENDIF.

    "--------------------------------------------------
    " STEP 03 - Return prepared target request
    "--------------------------------------------------
    rs_request = gs_worker_final.

  ENDMETHOD.


  METHOD is_prod_completion_allowed.

    rv_allowed = abap_false.

    "--------------------------------------------------
    " STEP 01 - Validate productive safety conditions
    "--------------------------------------------------
    IF is_rap_transition_enabled(
     is_request = is_request
   ) <> abap_true
   OR gv_worker_running <> abap_true
   OR gv_result_ready <> abap_true
   OR gv_result_written = abap_true
   OR go_test_sink IS BOUND.

      RETURN.

    ENDIF.

    "--------------------------------------------------
    " STEP 02 - Validate prepared request and JSON
    "--------------------------------------------------
    IF is_request <> gs_worker_final
       OR is_request-processingmode <> 'P'
       OR is_request-attemptcount <> 1
       OR iv_json IS INITIAL
       OR iv_json <> gv_worker_json.

      RETURN.

    ENDIF.

    "--------------------------------------------------
    " STEP 03 - Validate permitted terminal state
    "--------------------------------------------------
    DATA(lv_expected_status) =
      get_prod_mapping_status(
        is_request = is_request
        is_mapping = gs_worker_mapping
      ).

    IF lv_expected_status IS INITIAL
       OR lv_expected_status <> is_request-requeststatus.

      RETURN.

    ENDIF.

    "--------------------------------------------------
    " STEP 04 - Verify committed request before-image
    "--------------------------------------------------
    SELECT SINGLE *
      FROM zi_einv_rcm_req
      WHERE companycode        = @is_request-companycode
        AND accountingdocument = @is_request-accountingdocument
        AND fiscalyear         = @is_request-fiscalyear
        AND documenttype       = @is_request-documenttype
      INTO @DATA(ls_before).

    IF sy-subrc <> 0
       OR ls_before <> gs_worker_before
       OR ( ls_before-requeststatus <> 'PROCESSING'
            AND ( gv_rap_dispatch <> abap_true
                  OR gs_recovery_log IS INITIAL
                  OR ls_before-requeststatus <> 'UNKNOWN' ) )
       OR ls_before-processingmode <> 'P'
       OR ls_before-attemptcount <> 1.

      RETURN.

    ENDIF.

    "--------------------------------------------------
    " STEP 05 - Verify persisted JSON is unchanged
    "--------------------------------------------------
    SELECT SINGLE einv_json
      FROM ztsd_einv_json
      WHERE bukrs    = @is_request-companycode
        AND docno    = @is_request-accountingdocument
        AND doc_year = @is_request-fiscalyear
        AND doc_type = @is_request-documenttype
      INTO @DATA(lv_json).

    IF sy-subrc <> 0
       OR lv_json IS INITIAL
       OR lv_json <> gv_worker_json.

      RETURN.

    ENDIF.

    "--------------------------------------------------
    " STEP 06 - Prevent duplicate IRN persistence
    "--------------------------------------------------
    SELECT COUNT( * )
      FROM zei_invrefnum
      WHERE bukrs    = @is_request-companycode
        AND docno    = @is_request-accountingdocument
        AND doc_year = @is_request-fiscalyear
        AND doc_type = @is_request-documenttype
      INTO @DATA(lv_irn_count).

    IF lv_irn_count <> 0.
      RETURN.
    ENDIF.

    "Prevent reuse of an already stored IRN
    IF lv_expected_status = 'SUCCESS'.

      SELECT COUNT( * )
        FROM zei_invrefnum
        WHERE irn = @gs_worker_mapping-irn_row-irn
        INTO @DATA(lv_existing_irn).

      IF lv_existing_irn <> 0.
        RETURN.
      ENDIF.

    ENDIF.

    "--------------------------------------------------
    " STEP 07 - Check the original processing log before-image
    "--------------------------------------------------
    IF processing_log_matches( is_request = is_request ) <> abap_true.
      RETURN.
    ENDIF.

    "--------------------------------------------------
    " STEP 08 - Completion authorized
    "--------------------------------------------------
    rv_allowed = abap_true.

  ENDMETHOD.


  METHOD save_prod_result.

    CLEAR rs_result.

    "--------------------------------------------------
    " STEP 01 - Validate productive worker context
    "--------------------------------------------------
    IF is_rap_transition_enabled(
     is_request = is_request
   ) <> abap_true
   OR gv_worker_running <> abap_true
   OR gv_result_ready <> abap_true
   OR gv_result_written = abap_true
   OR go_test_sink IS BOUND.

      rs_result-message =
        'Productive persistence is not authorized.'.
      RETURN.

    ENDIF.

    "--------------------------------------------------
    " STEP 02 - Validate prepared completion
    "--------------------------------------------------
    IF is_request <> gs_worker_final
       OR is_request-processingmode <> 'P'
       OR is_request-attemptcount <> 1
       OR gv_worker_json IS INITIAL.

      rs_result-message =
        'Invalid productive completion data.'.
      RETURN.

    ENDIF.

    DATA(lv_expected_status) =
      get_prod_mapping_status(
        is_request = is_request
        is_mapping = gs_worker_mapping
      ).

    IF lv_expected_status IS INITIAL
       OR lv_expected_status <> is_request-requeststatus.

      rs_result-message =
        'Productive mapping and request status mismatch.'.
      RETURN.

    ENDIF.

    "--------------------------------------------------
    " STEP 03 - Reuse existing database writer
    "
    " SUCCESS: IRN and processing log
    " Other terminal states: Processing log only
    "--------------------------------------------------
    rs_result = write_rows(
      is_mapping = gs_worker_mapping
    ).

    "--------------------------------------------------
    " STEP 04 - Check database operation result
    "--------------------------------------------------
    IF rs_result-success <> abap_true
       OR rs_result-log_written <> abap_true
       OR rs_result-rollback_required = abap_true.

      rs_result-success           = abap_false.
      rs_result-rollback_required = abap_true.
      RETURN.

    ENDIF.

    "--------------------------------------------------
    " STEP 05 - Verify outcome-specific persistence
    "--------------------------------------------------
    DATA(lv_irn_expected) =
      xsdbool( lv_expected_status = 'SUCCESS' ).

    IF rs_result-irn_written <> lv_irn_expected.

      rs_result-success           = abap_false.
      rs_result-rollback_required = abap_true.
      rs_result-message =
        'IRN persistence result does not match request status.'.
      RETURN.

    ENDIF.

    "--------------------------------------------------
    " STEP 06 - Confirm additional save execution
    "--------------------------------------------------
    gv_result_written = abap_true.

    "Transaction ownership remains with RAP.
    "No COMMIT, ROLLBACK or HTTP execution.

  ENDMETHOD.


  METHOD clear_worker_context.

    CLEAR:
      gv_worker_running,
      gv_rap_dispatch,
      gs_recovery_log,
      gv_recovery_audit,
      gv_claim_pending,
      gv_result_ready,
      gv_result_written,
      gv_rap_test_active,
      gv_rap_test_fail_log,
      gv_rap_test_fault_hit,
      gs_worker_key,
      gs_worker_before,
      gs_worker_final,
      gv_worker_json,
      gs_worker_mapping.

  ENDMETHOD.


  METHOD get_prod_mapping_status.

    CLEAR rv_status.

    "--------------------------------------------------
    " STEP 01 - Validate productive request identity
    "--------------------------------------------------
    IF is_request-processingmode <> 'P'
       OR is_request-attemptcount <> 1
              OR ( is_request-documenttype <> 'RE'
            AND is_request-documenttype <> 'VI'
            AND is_request-documenttype <> 'RR'
            AND is_request-documenttype <> 'VN' )
       OR is_request-companycode IS INITIAL
       OR is_request-accountingdocument IS INITIAL
       OR is_request-fiscalyear IS INITIAL
       OR is_request-businessplace IS INITIAL
       OR is_request-selfinvoicenumber IS INITIAL
       OR is_request-selfinvoicedate IS INITIAL
       OR strlen( is_request-recipientgstin ) <> 15.

      RETURN.

    ENDIF.

    "--------------------------------------------------
    " STEP 02 - Validate common mapping attributes
    "--------------------------------------------------
    IF is_mapping-valid <> abap_true
       OR is_mapping-has_log <> abap_true
       OR is_mapping-message IS INITIAL
       OR is_mapping-log_row IS INITIAL
       OR is_mapping-log_row-message IS INITIAL.

      RETURN.

    ENDIF.

    "--------------------------------------------------
    " STEP 03 - Validate log document identity
    "--------------------------------------------------
    IF is_mapping-log_row-bukrs <> is_request-companycode
       OR is_mapping-log_row-docno <> is_request-accountingdocument
       OR is_mapping-log_row-doc_year <> is_request-fiscalyear
       OR is_mapping-log_row-doc_type <> is_request-documenttype
       OR is_mapping-log_row-method <> 'GENERATE_IRN'
       OR is_mapping-log_row-erdat IS INITIAL.

      RETURN.

    ENDIF.

    "--------------------------------------------------
    " STEP 04 - Validate outcome-specific mapping
    "--------------------------------------------------
    CASE is_mapping-outcome.

      WHEN 'S'.

        "Success requires IRN and processing log
        IF is_mapping-has_irn <> abap_true
           OR is_mapping-irn_row IS INITIAL
           OR is_mapping-log_row-status <>
                'IRN Generated Successfully'.

          RETURN.

        ENDIF.

        "Verify IRN document identity
        IF is_mapping-irn_row-bukrs <> is_request-companycode
           OR is_mapping-irn_row-docno <> is_request-accountingdocument
           OR is_mapping-irn_row-doc_year <> is_request-fiscalyear
           OR is_mapping-irn_row-doc_type <> is_request-documenttype
           OR is_mapping-irn_row-bupla <> is_request-businessplace
           OR is_mapping-irn_row-odn <> is_request-selfinvoicenumber
           OR is_mapping-irn_row-odn_date <> is_request-selfinvoicedate.

          RETURN.

        ENDIF.

        "Verify mandatory IRN attributes
        DATA(lv_irn) =
          CONV string( is_mapping-irn_row-irn ).

        DATA(lv_ackno) =
          CONV string( is_mapping-irn_row-ack_no ).

        DATA(lv_ackdt) =
          CONV string( is_mapping-irn_row-ack_date ).

        IF strlen( lv_irn ) <> 64
           OR lv_irn CN '0123456789abcdefABCDEF'
           OR strlen( lv_ackno ) <> 15
           OR lv_ackno CN '0123456789'
           OR strlen( lv_ackdt ) <> 19
           OR is_mapping-irn_row-irn_status <> 'ACT'
           OR is_mapping-irn_row-version <> 1
           OR is_mapping-irn_row-cancel_date IS NOT INITIAL
           OR is_mapping-irn_row-ernam IS INITIAL
           OR is_mapping-irn_row-ernam = 'MOCK_TEST'
           OR is_mapping-irn_row-erdat IS INITIAL
           OR is_mapping-irn_row-signed_inv IS INITIAL
           OR is_mapping-irn_row-signed_qrcode IS INITIAL.

          RETURN.

        ENDIF.

        "Reject existing mock response patterns
        IF is_mapping-irn_row-signed_inv CP 'MOCK_*'
           OR is_mapping-irn_row-signed_qrcode CP 'MOCK_*'.

          RETURN.

        ENDIF.

        rv_status = 'SUCCESS'.

      WHEN 'E'.

        "Rejected or preparation failure: no IRN
        IF is_mapping-has_irn <> abap_false
           OR is_mapping-irn_row IS NOT INITIAL.

          RETURN.

        ENDIF.

        CASE is_mapping-log_row-status.

          WHEN 'IRN Rejected'.
            rv_status = 'REJECTED'.

          WHEN 'IRN Preparation Failed'.
            rv_status = 'PREP_ERROR'.

          WHEN OTHERS.
            RETURN.

        ENDCASE.

      WHEN 'U'.

        "Unknown outcome requires reconciliation
        IF is_mapping-has_irn <> abap_false
           OR is_mapping-irn_row IS NOT INITIAL
           OR is_mapping-log_row-status <> 'IRN Outcome Unknown'.

          RETURN.

        ENDIF.

        rv_status = 'UNKNOWN'.

      WHEN OTHERS.

        RETURN.

    ENDCASE.

    "Read-only mapping validation.
    "No database modification or HTTP execution.

  ENDMETHOD.


  METHOD is_rap_transition_enabled.

    rv_allowed = abap_false.

    "==================================================
    " Normal productive execution
    "==================================================
    IF gv_rap_test_active <> abap_true.

      rv_allowed =
        zcl_einv_rcm_request=>is_productive_enabled( ).

      RETURN.

    ENDIF.

    "==================================================
    " Private isolated ABAP Unit execution
    "
    " Both actual productive switches must remain OFF.
    "==================================================
    IF zcl_einv_rcm_request=>is_productive_enabled( )
         <> abap_false

       OR zcl_einv_rcm=>gc_live_irn_enabled
            <> abap_false

       OR gv_worker_running <> abap_true

       OR go_test_sink IS BOUND.

      RETURN.

    ENDIF.

    "==================================================
    " Restrict execution to synthetic test identity
    "==================================================
    IF is_request-companycode <> 'TST0'
       OR is_request-accountingdocument <> '9999999999'
       OR is_request-fiscalyear <> '2099'
       OR is_request-documenttype <> 'RE'
       OR is_request-processingmode <> 'P'.

      RETURN.

    ENDIF.

    "==================================================
    " Verify active worker ownership
    "==================================================
    IF gs_worker_key-companycode <>
         is_request-companycode

       OR gs_worker_key-accountingdocument <>
            is_request-accountingdocument

       OR gs_worker_key-fiscalyear <>
            is_request-fiscalyear

       OR gs_worker_key-documenttype <>
            is_request-documenttype.

      RETURN.

    ENDIF.

    rv_allowed = abap_true.

  ENDMETHOD.
ENDCLASS.
