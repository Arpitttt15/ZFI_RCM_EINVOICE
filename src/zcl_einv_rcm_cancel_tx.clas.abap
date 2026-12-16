CLASS zcl_einv_rcm_cancel_tx DEFINITION
  PUBLIC
  FINAL
  CREATE PRIVATE.

  PUBLIC SECTION.

    TYPES:
      BEGIN OF ty_result,
        success TYPE abap_bool,
        message TYPE string,
        claim   TYPE zteinv_rcm_can,
      END OF ty_result.


    TYPES:
      BEGIN OF ty_worker_result,
        request_status   TYPE zteinv_rcm_can-req_status,
        claim_committed  TYPE abap_bool,
        post_attempted   TYPE abap_bool,
        result_committed TYPE abap_bool,
        message          TYPE string,
      END OF ty_worker_result.

    "Transaction owner only: dedicated clean SAP LUW outside RAP.
    "Never call from a RAP handler, saver, or a dirty consumer LUW.
    CLASS-METHODS run_productive
      IMPORTING
                im_bukrs         TYPE bukrs
                im_docno         TYPE zei_j_1ig_docno
                im_year          TYPE gjahr
                im_type          TYPE zei_invrefnum-doc_type
                im_reason        TYPE string
                im_remarks       TYPE string
      RETURNING VALUE(rs_result) TYPE ty_worker_result.

    TYPES:
      BEGIN OF ty_rap_key,
        bukrs    TYPE bukrs,
        docno    TYPE zei_j_1ig_docno,
        doc_year TYPE gjahr,
        doc_type TYPE zei_invrefnum-doc_type,
      END OF ty_rap_key,
      BEGIN OF ty_rap_result,
        staged         TYPE abap_bool,
        already_saved  TYPE abap_bool,
        request_status TYPE zteinv_rcm_can-req_status,
        message        TYPE string,
      END OF ty_rap_result.

    CLASS-METHODS from_invoice
      IMPORTING
                is_key           TYPE ty_rap_key
                iv_purpose       TYPE c
                iv_reason        TYPE string OPTIONAL
                iv_remarks       TYPE string OPTIONAL
      RETURNING VALUE(rs_result) TYPE ty_rap_result.

    CLASS-METHODS check_rap_save
      IMPORTING is_key          TYPE ty_rap_key
      RETURNING VALUE(rv_error) TYPE string.

    CLASS-METHODS save_from_invoice
      IMPORTING is_key          TYPE ty_rap_key
      RETURNING VALUE(rv_error) TYPE string.

    CLASS-METHODS clear_rap_context.

  PROTECTED SECTION.

  PRIVATE SECTION.

    CONSTANTS:
      gc_processing TYPE c LENGTH 12 VALUE 'PROCESSING',
      gc_unknown    TYPE c LENGTH 12 VALUE 'UNKNOWN',
      gc_prep_error TYPE c LENGTH 12 VALUE 'PREP_ERROR'.
    "Isolated ABAP Unit execution only.
    CLASS-DATA gv_test_active TYPE abap_bool.

    CLASS-DATA:
      gs_rap_key            TYPE ty_rap_key,
      gs_rap_before         TYPE zteinv_rcm_can,
      gs_rap_next           TYPE zteinv_rcm_can,
      gs_rap_irn            TYPE zei_invrefnum,
      gv_original_json      TYPE string,
      gv_cancel_json_before TYPE string,
      gv_cancel_json        TYPE string,
      gv_rap_ready          TYPE abap_bool,
      gv_rap_write_started  TYPE abap_bool.

    CLASS-METHODS rap_enabled
      RETURNING VALUE(rv_enabled) TYPE abap_bool.

    CLASS-METHODS stage_rap_cancellation
      IMPORTING
                is_key           TYPE ty_rap_key
                iv_purpose       TYPE c
                iv_reason        TYPE string
                iv_remarks       TYPE string
      RETURNING VALUE(rs_result) TYPE ty_rap_result.

    CLASS-METHODS compose_rap_result
      IMPORTING
                is_claim        TYPE zteinv_rcm_can
                is_http         TYPE zcl_einv_rcm=>ty_http_result
                iv_recovery     TYPE abap_bool
                iv_audit        TYPE string
                iv_ack_date     TYPE string
      RETURNING VALUE(rs_final) TYPE zteinv_rcm_can.

    CLASS-METHODS write_rap_pending
      RETURNING VALUE(rv_error) TYPE string.

    CLASS-METHODS is_test_allowed
      IMPORTING
        im_bukrs          TYPE bukrs
        im_docno          TYPE zei_j_1ig_docno
        im_year           TYPE gjahr
        im_type           TYPE zei_invrefnum-doc_type
      RETURNING
        VALUE(rv_allowed) TYPE abap_bool.

    CLASS-METHODS claim
      IMPORTING
        im_bukrs         TYPE bukrs
        im_docno         TYPE zei_j_1ig_docno
        im_year          TYPE gjahr
        im_type          TYPE zei_invrefnum-doc_type
        im_reason        TYPE string
        im_remarks       TYPE string
      RETURNING
        VALUE(rs_result) TYPE ty_result.

    CLASS-METHODS claim_core
      IMPORTING
        im_bukrs         TYPE bukrs
        im_docno         TYPE zei_j_1ig_docno
        im_year          TYPE gjahr
        im_type          TYPE zei_invrefnum-doc_type
        im_reason        TYPE string
        im_remarks       TYPE string
      RETURNING
        VALUE(rs_result) TYPE ty_result.

    CLASS-METHODS prepare_claim_image
      IMPORTING
        im_bukrs         TYPE bukrs
        im_docno         TYPE zei_j_1ig_docno
        im_year          TYPE gjahr
        im_type          TYPE zei_invrefnum-doc_type
        im_reason        TYPE string
        im_remarks       TYPE string
      RETURNING
        VALUE(rs_result) TYPE ty_result.

    CLASS-METHODS complete
      IMPORTING
        is_claim         TYPE zteinv_rcm_can
        is_http          TYPE zcl_einv_rcm=>ty_http_result
      RETURNING
        VALUE(rs_result) TYPE ty_result.

    CLASS-METHODS complete_core
      IMPORTING
        is_claim         TYPE zteinv_rcm_can
        is_http          TYPE zcl_einv_rcm=>ty_http_result
      RETURNING
        VALUE(rs_result) TYPE ty_result.

    "==================================================
    " Confirmed cancellation persistence
    " Isolated ABAP Unit execution only
    "==================================================
    CONSTANTS gc_cancelled
      TYPE c LENGTH 12 VALUE 'CANCELLED'.

    TYPES:
      BEGIN OF ty_confirmed_result,
        success           TYPE abap_bool,
        rollback_required TYPE abap_bool,
        irn_written       TYPE abap_bool,
        claim_written     TYPE abap_bool,
        message           TYPE string,
      END OF ty_confirmed_result.
    "Private isolated confirmation context
    CLASS-DATA:
      gv_confirmed_test_active TYPE abap_bool,
      gv_confirmed_fault_at    TYPE c LENGTH 1.

    CLASS-METHODS save_confirmed_test
      IMPORTING
        is_claim         TYPE zteinv_rcm_can
        is_http          TYPE zcl_einv_rcm=>ty_http_result
      RETURNING
        VALUE(rs_result) TYPE ty_confirmed_result.
ENDCLASS.



CLASS zcl_einv_rcm_cancel_tx IMPLEMENTATION.


  METHOD from_invoice.

    IF ( iv_purpose <> 'N' AND iv_purpose <> 'X' AND iv_purpose <> 'Y' )
       OR zbp_i_billing_inv_rcm=>consume_claim_scope(
            im_bukrs = is_key-bukrs
            im_docno = is_key-docno
            im_year = is_key-doc_year
            im_type = is_key-doc_type
            iv_purpose = iv_purpose
          ) <> abap_true.
      rs_result-message = 'No valid invoice cancellation scope.'.
      RETURN.
    ENDIF.

    rs_result = stage_rap_cancellation(
      is_key = is_key
      iv_purpose = iv_purpose
      iv_reason = iv_reason
      iv_remarks = iv_remarks
    ).

  ENDMETHOD.


  METHOD rap_enabled.

    rv_enabled = xsdbool(
      zcl_einv_rcm_request=>is_productive_enabled( ) = abap_true
      AND zcl_einv_rcm=>is_live_irn_enabled( ) = abap_true
      AND zcl_einv_rcm_cancel=>is_live_cancel_enabled( ) = abap_true
      AND gv_test_active = abap_false
      AND gv_confirmed_test_active = abap_false
    ).

  ENDMETHOD.


  METHOD stage_rap_cancellation.

    IF rap_enabled( ) <> abap_true.
      rs_result-message = 'Live IRN cancellation is disabled.'.
      RETURN.
    ENDIF.

    IF gv_rap_ready = abap_true OR gs_rap_key IS NOT INITIAL.
      rs_result-message = 'A cancellation operation is already staged in this transaction.'.
      RETURN.
    ENDIF.

    IF is_key-bukrs IS INITIAL
       OR is_key-docno IS INITIAL
       OR is_key-doc_year IS INITIAL
       OR ( is_key-doc_type <> 'RE'
            AND is_key-doc_type <> 'VI'
            AND is_key-doc_type <> 'RR'
            AND is_key-doc_type <> 'VN' ).

      rs_result-message =
        'Incomplete or unsupported cancellation identity.'.
      RETURN.

    ENDIF.

    TRY.
        SET LOCKS OF zi_einv_rcm_req
          ENTITY rcmrequest
          FROM VALUE #(
            (
              companycode = is_key-bukrs
              accountingdocument = is_key-docno
              fiscalyear = is_key-doc_year
              documenttype = is_key-doc_type
            )
          )
          FAILED DATA(ls_lock_failed).

        IF ls_lock_failed IS NOT INITIAL.
          rs_result-message = 'Unable to lock the original RCM request.'.
          RETURN.
        ENDIF.

        DATA(lv_user) = cl_abap_context_info=>get_user_technical_name( ).
        IF lv_user IS INITIAL.
          rs_result-message = 'Cancellation user could not be verified.'.
          RETURN.
        ENDIF.

        SELECT SINGLE * FROM zteinv_rcm_can
          WHERE bukrs = @is_key-bukrs
            AND docno = @is_key-docno
            AND doc_year = @is_key-doc_year
            AND doc_type = @is_key-doc_type
          INTO @DATA(ls_claim).

        IF iv_purpose = 'N'.
          IF ls_claim IS NOT INITIAL.
            rs_result-message = 'A cancellation request already exists; review its status.'.
            RETURN.
          ENDIF.
        ELSEIF ls_claim IS INITIAL OR ls_claim-created_by <> lv_user
            OR ls_claim-attempt_count <> 1.
          rs_result-message = 'No cancellation claim is available for the current user.'.
          RETURN.
        ENDIF.

        SELECT * FROM zei_invrefnum
          WHERE bukrs = @is_key-bukrs
            AND docno = @is_key-docno
            AND doc_year = @is_key-doc_year
            AND doc_type = @is_key-doc_type
          INTO TABLE @DATA(lt_irn) UP TO 2 ROWS.

        IF lines( lt_irn ) <> 1.
          rs_result-message = 'Original IRN is missing or not unique.'.
          RETURN.
        ENDIF.
        DATA(ls_irn) = lt_irn[ 1 ].

        IF iv_purpose <> 'N' AND ls_claim-req_status = gc_cancelled.
          IF ls_irn-irn_status = 'CAN' AND ls_irn-irn = ls_claim-irn
             AND ls_claim-cancel_date IS NOT INITIAL
             AND ls_irn-cancel_date = ls_claim-cancel_date
             AND ls_claim-candidate_valid = abap_true.
            rs_result-already_saved = abap_true.
            rs_result-request_status = gc_cancelled.
            rs_result-message = 'The cancellation is already recorded in SAP.'.
          ELSE.
            rs_result-message = 'The cancellation record requires reconciliation.'.
          ENDIF.
          RETURN.
        ENDIF.

        DATA(lv_recovery) = xsdbool( iv_purpose = 'Y' ).
        IF ( iv_purpose = 'X' AND
             ( ls_claim-req_status <> gc_processing
               OR ls_claim-post_attempted <> abap_false ) )
           OR ( iv_purpose = 'Y' AND ls_claim-req_status <> gc_processing
                AND ls_claim-req_status <> gc_unknown ).
          rs_result-message = 'The committed cancellation state is not eligible for this action.'.
          RETURN.
        ENDIF.

        rs_result-message = zcl_einv_rcm_cancel=>get_live_blocker(
          im_bukrs = is_key-bukrs
          im_docno = is_key-docno
          im_year = is_key-doc_year
          im_type = is_key-doc_type
          iv_rap = abap_true
          iv_recovery = lv_recovery
        ).
        IF rs_result-message IS NOT INITIAL.
          RETURN.
        ENDIF.

        DATA(lv_reason) = COND string(
          WHEN iv_purpose = 'N' THEN iv_reason
          ELSE CONV string( ls_claim-cancel_reason )
        ).
        DATA(lv_remarks) = COND string(
          WHEN iv_purpose = 'N' THEN iv_remarks
          ELSE CONV string( ls_claim-cancel_remarks )
        ).
        DATA(ls_prepared) = zcl_einv_rcm_cancel=>prepare_cancel(
          im_bukrs = is_key-bukrs
          im_docno = is_key-docno
          im_year = is_key-doc_year
          im_type = is_key-doc_type
          im_reason = lv_reason
          im_remarks = lv_remarks
          iv_rap = abap_true
        ).
        IF ls_prepared-success <> abap_true.
          rs_result-message = ls_prepared-message.
          RETURN.
        ENDIF.

        "A repeat POST might perform the first cancellation. Keep the fresh window.
        DATA(ls_window) = zcl_einv_rcm_cancel=>check_live_window( ls_prepared-ack_date ).
        IF ls_window-allowed <> abap_true.
          rs_result-message = ls_window-message.
          RETURN.
        ENDIF.

        SELECT SINGLE einv_json, einv_can_json
          FROM ztsd_einv_json
          WHERE bukrs = @is_key-bukrs
            AND docno = @is_key-docno
            AND doc_year = @is_key-doc_year
            AND doc_type = @is_key-doc_type
          INTO @DATA(ls_payload).
        IF sy-subrc <> 0 OR ls_payload-einv_json IS INITIAL.
          rs_result-message = 'The original generation payload is unavailable.'.
          RETURN.
        ENDIF.

        DATA lv_cancel_json TYPE ztsd_einv_json-einv_can_json.
        IF iv_purpose = 'N'.
          IF ls_payload-einv_can_json IS NOT INITIAL.
            rs_result-message = 'Cancellation JSON already exists and requires reconciliation.'.
            RETURN.
          ENDIF.
          lv_cancel_json = ls_prepared-json_payload.
          IF CONV string( lv_cancel_json ) <> ls_prepared-json_payload.
            rs_result-message = 'The cancellation payload does not fit the existing store.'.
            RETURN.
          ENDIF.
        ELSE.
          IF ls_payload-einv_can_json IS INITIAL
             OR CONV string( ls_payload-einv_can_json ) <> ls_prepared-json_payload.
            rs_result-message = 'The original cancellation JSON is unavailable or differs.'.
            RETURN.
          ENDIF.
          lv_cancel_json = ls_payload-einv_can_json.
        ENDIF.

        DATA ls_next TYPE zteinv_rcm_can.
        IF iv_purpose = 'N'.
          DATA(ls_staging) = prepare_claim_image(
            im_bukrs = is_key-bukrs
            im_docno = is_key-docno
            im_year = is_key-doc_year
            im_type = is_key-doc_type
            im_reason = lv_reason
            im_remarks = lv_remarks
          ).
          IF ls_staging-success <> abap_true.
            rs_result-message = ls_staging-message.
            RETURN.
          ENDIF.

          ls_next = ls_staging-claim.
          IF CONV string( ls_next-irn ) <> ls_prepared-irn
             OR CONV string( ls_next-gstin ) <> ls_prepared-gstin
             OR CONV string( ls_next-cancel_reason ) <> lv_reason
             OR CONV string( ls_next-cancel_remarks ) <> lv_remarks
             OR ls_next-created_by <> lv_user.
            rs_result-message = 'Cancellation claim differs from the approved intent.'.
            RETURN.
          ENDIF.
          ls_next-message = 'Cancellation intent staged for RAP save.'.
        ELSE.
          IF CONV string( ls_claim-irn ) <> ls_prepared-irn
             OR CONV string( ls_claim-gstin ) <> ls_prepared-gstin.
            rs_result-message = 'The committed IRN or registration has changed.'.
            RETURN.
          ENDIF.

          DATA lv_audit TYPE string.
          IF lv_recovery = abap_true.
            lv_audit = |{ ls_claim-message } [Prior { ls_claim-req_status } | &&
                       |{ ls_claim-error_code } HTTP={ ls_claim-http_code } | &&
                       |POST={ ls_claim-post_attempted } Candidate={ ls_claim-candidate_valid } | &&
                       |Date={ ls_claim-cancel_date } { ls_claim-changed_by } | &&
                       |{ ls_claim-changed_date } { ls_claim-changed_time }]|.
            DATA(lv_preview) = |{ lv_audit } [RECOVER_CANCEL CANCELLED seen={ repeat( val = 'x' occ = 19 ) }]|.
            DATA lv_evidence TYPE zteinv_rcm_can-message.
            lv_evidence = lv_preview.
            IF CONV string( lv_evidence ) <> lv_preview.
              rs_result-message = 'The cancellation log cannot retain the prior evidence.'.
              RETURN.
            ENDIF.
          ENDIF.

          DATA(ls_http) = zcl_einv_rcm_cancel=>submit_http(
            im_bukrs = is_key-bukrs
            im_docno = is_key-docno
            im_year = is_key-doc_year
            im_type = is_key-doc_type
            im_reason = lv_reason
            im_remarks = lv_remarks
            is_claim = ls_claim
            iv_rap = abap_true
            iv_expected_json = CONV string( lv_cancel_json )
            iv_recovery = lv_recovery
          ).
          IF ls_http-status = 'B' AND ls_http-post_attempted <> abap_true.
            rs_result-message = ls_http-message.
            RETURN.
          ENDIF.

          ls_next = compose_rap_result(
            is_claim = ls_claim
            is_http = ls_http
            iv_recovery = lv_recovery
            iv_audit = lv_audit
            iv_ack_date = ls_prepared-ack_date
          ).
          IF ls_next IS INITIAL.
            rs_result-message = 'Cancellation outcome requires reconciliation.'.
            RETURN.
          ENDIF.
        ENDIF.

        gs_rap_key = is_key.
        gs_rap_before = ls_claim.
        gs_rap_next = ls_next.
        gs_rap_irn = ls_irn.
        gv_original_json = ls_payload-einv_json.
        gv_cancel_json_before = ls_payload-einv_can_json.
        gv_cancel_json = lv_cancel_json.
        gv_rap_ready = abap_true.
        rs_result-staged = abap_true.
        rs_result-request_status = ls_next-req_status.
        rs_result-message = ls_next-message.

      CATCH cx_root.
        clear_rap_context( ).
        rs_result-message = 'Cancellation could not be confirmed. Review the committed state.'.
    ENDTRY.

  ENDMETHOD.


  METHOD compose_rap_result.

    DATA(ls_mapping) = zcl_einv_rcm_cancel_map=>map_response(
      im_expected_irn = CONV string( is_claim-irn )
      is_http = is_http
      iv_recovery = iv_recovery
    ).
    rs_final = is_claim.
    rs_final-post_attempted = xsdbool(
      is_claim-post_attempted = abap_true OR is_http-post_attempted = abap_true
    ).
    rs_final-http_code = ls_mapping-http_code.
    rs_final-candidate_valid = ls_mapping-candidate_valid.
    rs_final-error_code = ls_mapping-error_code.
    rs_final-changed_by = cl_abap_context_info=>get_user_technical_name( ).
    rs_final-changed_date = cl_abap_context_info=>get_system_date( ).
    rs_final-changed_time = cl_abap_context_info=>get_system_time( ).
    DATA lv_irn_date TYPE zei_invrefnum-cancel_date.
    DATA lv_cancel_date TYPE zteinv_rcm_can-cancel_date.
    lv_irn_date = ls_mapping-cancel_date.
    lv_cancel_date = ls_mapping-cancel_date.

    IF ls_mapping-outcome = zcl_einv_rcm_cancel_map=>gc_confirmed
       AND ls_mapping-candidate_valid = abap_true
       AND is_http-post_attempted = abap_true
       AND to_lower( ls_mapping-irn ) = to_lower( CONV string( is_claim-irn ) )
       AND ls_mapping-cancel_date IS NOT INITIAL
       AND CONV string( lv_irn_date ) = ls_mapping-cancel_date
       AND CONV string( lv_cancel_date ) = ls_mapping-cancel_date
       AND zcl_einv_rcm_cancel=>is_authoritative_date_valid(
             im_ack_date = iv_ack_date
             im_cancel_date = ls_mapping-cancel_date
           ) = abap_true.
      rs_final-req_status = gc_cancelled.
      rs_final-cancel_date = lv_cancel_date.
      CLEAR rs_final-error_code.
      rs_final-message = 'Provider cancellation confirmed for the original IRN.'.
    ELSEIF is_http-post_attempted <> abap_true AND iv_recovery <> abap_true.
      rs_final-req_status = gc_prep_error.
      rs_final-message = 'Cancellation preparation failed before POST.'.
    ELSE.
      rs_final-req_status = gc_unknown.
      IF rs_final-error_code IS INITIAL.
        rs_final-error_code = 'AUTHORITY_UNVERIFIED'.
      ENDIF.
      rs_final-message = 'Cancellation outcome unconfirmed. Reconciliation required.'.
      IF ls_mapping-cancel_date IS NOT INITIAL.
        rs_final-message = |{ rs_final-message } Unverified timestamp: { ls_mapping-cancel_date }.|.
      ENDIF.
    ENDIF.

    IF iv_recovery = abap_true.
      DATA(lv_note) = |{ iv_audit } [RECOVER_CANCEL { rs_final-req_status }|.
      IF ls_mapping-cancel_date IS NOT INITIAL.
        lv_note = |{ lv_note } seen={ ls_mapping-cancel_date }|.
      ENDIF.
      lv_note = lv_note && ']'.
      rs_final-message = lv_note.
      IF CONV string( rs_final-message ) <> lv_note.
        CLEAR rs_final.
      ENDIF.
    ENDIF.

  ENDMETHOD.


  METHOD check_rap_save.

    IF gv_rap_ready <> abap_true OR gv_rap_write_started = abap_true
       OR gs_rap_key <> is_key OR rap_enabled( ) <> abap_true
       OR gs_rap_next-created_by <> cl_abap_context_info=>get_user_technical_name( ).
      rv_error = 'The cancellation save context is unavailable.'.
      RETURN.
    ENDIF.

    SELECT SINGLE * FROM zteinv_rcm_can
      WHERE bukrs = @is_key-bukrs
        AND docno = @is_key-docno
        AND doc_year = @is_key-doc_year
        AND doc_type = @is_key-doc_type
      INTO @DATA(ls_current).
    IF ls_current <> gs_rap_before.
      rv_error = 'The cancellation request changed before save.'.
      RETURN.
    ENDIF.

    SELECT SINGLE einv_json, einv_can_json
      FROM ztsd_einv_json
      WHERE bukrs = @is_key-bukrs
        AND docno = @is_key-docno
        AND doc_year = @is_key-doc_year
        AND doc_type = @is_key-doc_type
      INTO @DATA(ls_payload).
    IF sy-subrc <> 0
       OR CONV string( ls_payload-einv_json ) <> gv_original_json
       OR CONV string( ls_payload-einv_can_json ) <> gv_cancel_json_before
       OR gv_cancel_json IS INITIAL.
      rv_error = 'The original payload changed before cancellation save.'.
      RETURN.
    ENDIF.

    SELECT * FROM zei_invrefnum
      WHERE bukrs = @is_key-bukrs
        AND docno = @is_key-docno
        AND doc_year = @is_key-doc_year
        AND doc_type = @is_key-doc_type
      INTO TABLE @DATA(lt_irn) UP TO 2 ROWS.
    IF lines( lt_irn ) <> 1 OR lt_irn[ 1 ] <> gs_rap_irn.
      rv_error = 'The original IRN changed before cancellation save.'.
    ENDIF.

  ENDMETHOD.


  METHOD save_from_invoice.

    IF zbp_i_billing_inv_rcm=>consume_claim_scope(
         im_bukrs = is_key-bukrs
         im_docno = is_key-docno
         im_year = is_key-doc_year
         im_type = is_key-doc_type
         iv_purpose = 'V'
       ) <> abap_true.
      rv_error = 'The cancellation saver has no valid scope.'.
      RETURN.
    ENDIF.

    rv_error = check_rap_save( is_key ).
    IF rv_error IS NOT INITIAL.
      RETURN.
    ENDIF.

    gv_rap_write_started = abap_true.
    rv_error = write_rap_pending( ).

  ENDMETHOD.


  METHOD write_rap_pending.

    TRY.
        IF gs_rap_before IS INITIAL.
          INSERT zteinv_rcm_can FROM @gs_rap_next.
          IF sy-subrc <> 0 OR sy-dbcnt <> 1.
            rv_error = 'The cancellation intent could not be saved.'.
            RETURN.
          ENDIF.

          DATA lv_cancel_json TYPE ztsd_einv_json-einv_can_json.
          lv_cancel_json = gv_cancel_json.
          UPDATE ztsd_einv_json
            SET einv_can_json = @lv_cancel_json
            WHERE bukrs = @gs_rap_next-bukrs
              AND docno = @gs_rap_next-docno
              AND doc_year = @gs_rap_next-doc_year
              AND doc_type = @gs_rap_next-doc_type.
          IF sy-subrc <> 0 OR sy-dbcnt <> 1.
            rv_error = 'The immutable cancellation payload could not be saved.'.
          ENDIF.
          RETURN.
        ENDIF.

        IF gs_rap_next-req_status = gc_cancelled.
          DATA lv_cancel_date TYPE zei_invrefnum-cancel_date.
          lv_cancel_date = gs_rap_next-cancel_date.
          UPDATE zei_invrefnum
            SET irn_status = 'CAN',
                cancel_date = @lv_cancel_date
            WHERE bukrs = @gs_rap_irn-bukrs
              AND docno = @gs_rap_irn-docno
              AND doc_year = @gs_rap_irn-doc_year
              AND doc_type = @gs_rap_irn-doc_type
              AND version = @gs_rap_irn-version
              AND irn = @gs_rap_irn-irn
              AND irn_status = 'ACT'
              AND cancel_date = @gs_rap_irn-cancel_date.
          IF sy-subrc <> 0 OR sy-dbcnt <> 1.
            rv_error = 'The original IRN status could not be saved.'.
            RETURN.
          ENDIF.
        ENDIF.

        UPDATE zteinv_rcm_can
          SET req_status = @gs_rap_next-req_status,
              post_attempted = @gs_rap_next-post_attempted,
              http_code = @gs_rap_next-http_code,
              candidate_valid = @gs_rap_next-candidate_valid,
              cancel_date = @gs_rap_next-cancel_date,
              error_code = @gs_rap_next-error_code,
              message = @gs_rap_next-message,
              changed_by = @gs_rap_next-changed_by,
              changed_date = @gs_rap_next-changed_date,
              changed_time = @gs_rap_next-changed_time
          WHERE bukrs = @gs_rap_before-bukrs
            AND docno = @gs_rap_before-docno
            AND doc_year = @gs_rap_before-doc_year
            AND doc_type = @gs_rap_before-doc_type
            AND irn = @gs_rap_before-irn
            AND gstin = @gs_rap_before-gstin
            AND created_by = @gs_rap_before-created_by
            AND req_status = @gs_rap_before-req_status
            AND attempt_count = @gs_rap_before-attempt_count.
        IF sy-subrc <> 0 OR sy-dbcnt <> 1.
          rv_error = 'The cancellation result could not be saved.'.
        ENDIF.
      CATCH cx_sy_open_sql_db.
        rv_error = 'Cancellation persistence failed.'.
    ENDTRY.

  ENDMETHOD.


  METHOD clear_rap_context.

    CLEAR: gs_rap_key, gs_rap_before, gs_rap_next, gs_rap_irn,
           gv_original_json, gv_cancel_json_before, gv_cancel_json,
           gv_rap_ready, gv_rap_write_started.

  ENDMETHOD.


  METHOD is_test_allowed.
    rv_allowed = abap_false.

    "==================================================
    " STEP 01 - Isolated test execution only
    "==================================================
    IF gv_test_active <> abap_true.
      RETURN.
    ENDIF.

    "==================================================
    " STEP 02 - All productive switches must be OFF
    "==================================================
    IF zcl_einv_rcm_request=>is_productive_enabled( )
         <> abap_false
       OR zcl_einv_rcm=>is_live_irn_enabled( )
         <> abap_false
       OR zcl_einv_rcm_cancel=>is_live_cancel_enabled( )
         <> abap_false.
      RETURN.
    ENDIF.

    "==================================================
    " STEP 03 - Restrict to synthetic document identity
    "==================================================
    IF im_bukrs <> 'TST0'
       OR im_docno <> '9999999999'
       OR im_year <> '2099'
       OR im_type <> 'RE'.
      RETURN.
    ENDIF.
    rv_allowed = abap_true.
  ENDMETHOD.


  METHOD claim.
    CLEAR rs_result.

    "==================================================
    " STEP 01 - Mandatory test execution guard
    "==================================================
    IF is_test_allowed(
         im_bukrs = im_bukrs
         im_docno = im_docno
         im_year  = im_year
         im_type  = im_type
       ) <> abap_true.
      rs_result-message =
        'Cancellation claim execution is disabled.'.
      RETURN.
    ENDIF.
    rs_result = claim_core(
      im_bukrs = im_bukrs im_docno = im_docno
      im_year = im_year im_type = im_type
      im_reason = im_reason im_remarks = im_remarks ).
  ENDMETHOD.


  METHOD claim_core.

    rs_result = prepare_claim_image(
      im_bukrs = im_bukrs
      im_docno = im_docno
      im_year = im_year
      im_type = im_type
      im_reason = im_reason
      im_remarks = im_remarks
    ).
    IF rs_result-success <> abap_true.
      RETURN.
    ENDIF.

    DATA(ls_claim) = rs_result-claim.
    TRY.
        INSERT zteinv_rcm_can FROM @ls_claim.
        IF sy-subrc <> 0 OR sy-dbcnt <> 1.
          CLEAR rs_result.
          rs_result-message = 'Cancellation claim already exists or insert failed.'.
          RETURN.
        ENDIF.
        rs_result-message = 'Cancellation claim prepared for commit.'.
      CATCH cx_sy_open_sql_db.
        CLEAR rs_result.
        rs_result-message = 'Cancellation claim database operation failed.'.
    ENDTRY.

  ENDMETHOD.


  METHOD prepare_claim_image.
    CLEAR rs_result.
    TRY.

        "==============================================
        " STEP 02 - Read successful generation request
        "==============================================
        SELECT SINGLE *
          FROM zteinv_rcm_req
          WHERE bukrs    = @im_bukrs
            AND docno    = @im_docno
            AND doc_year = @im_year
            AND doc_type = @im_type
          INTO @DATA(ls_request).
        IF sy-subrc <> 0.
          rs_result-message =
            'Original generation request not found.'.
          RETURN.
        ENDIF.
        IF ls_request-proc_mode <> 'P'
           OR ls_request-req_status <> 'SUCCESS'
           OR ls_request-attempt_count <> 1.
          rs_result-message =
            'Original generation request is not successful.'.
          RETURN.
        ENDIF.

        "==============================================
        " STEP 03 - Read original IRN record
        "==============================================
        SELECT *
          FROM zei_invrefnum
          WHERE bukrs    = @im_bukrs
            AND docno    = @im_docno
            AND doc_year = @im_year
            AND doc_type = @im_type
          INTO TABLE @DATA(lt_irn).
        IF lines( lt_irn ) <> 1.
          rs_result-message =
            'Original IRN is missing or not unique.'.
          RETURN.
        ENDIF.
        DATA(ls_irn) = lt_irn[ 1 ].

        "==============================================
        " STEP 04 - Validate cancellation eligibility
        "==============================================
        IF ls_irn-irn_status <> 'ACT'
           OR ls_irn-cancel_date IS NOT INITIAL
           OR ls_irn-ack_no IS INITIAL
           OR ls_irn-ack_date IS INITIAL.
          rs_result-message =
            'Only an active and complete IRN can be cancelled.'.
          RETURN.
        ENDIF.
        IF ls_irn-bupla IS INITIAL
           OR ls_irn-bupla <> ls_request-bupla
           OR ls_irn-odn <> ls_request-odn
           OR ls_irn-odn_date <> ls_request-odn_date.
          rs_result-message =
            'Original IRN identity mismatch.'.
          RETURN.
        ENDIF.
        IF strlen( ls_request-gstin ) <> 15.
          rs_result-message =
            'Original registration GSTIN is invalid.'.
          RETURN.
        ENDIF.

        "==============================================
        " STEP 05 - Reuse verified payload validation
        "==============================================
        DATA(ls_payload) =
          zcl_einv_rcm_cancel=>build_payload(
            im_irn     = CONV string( ls_irn-irn )
            im_reason  = im_reason
            im_remarks = im_remarks
          ).
        IF ls_payload-success <> abap_true.
          rs_result-message = ls_payload-message.
          RETURN.
        ENDIF.

        "==============================================
        " STEP 06 - Prepare cancellation claim
        "==============================================
        DATA(ls_claim) = VALUE zteinv_rcm_can(
          client         = sy-mandt
          bukrs          = im_bukrs
          docno          = im_docno
          doc_year       = im_year
          doc_type       = im_type
          irn            = ls_irn-irn
          gstin          = ls_request-gstin
          req_status     = gc_processing
          attempt_count  = 1
          cancel_reason  = im_reason
          cancel_remarks = im_remarks
          created_by     =
            cl_abap_context_info=>get_user_technical_name( )
          created_date   =
            cl_abap_context_info=>get_system_date( )
          created_time   =
            cl_abap_context_info=>get_system_time( )
          message        = 'Cancellation claim acquired.'
        ).
        ls_claim-changed_by =
          ls_claim-created_by.
        ls_claim-changed_date =
          ls_claim-created_date.
        ls_claim-changed_time =
          ls_claim-created_time.

        rs_result-success = abap_true.
        rs_result-claim = ls_claim.
        rs_result-message = 'Cancellation claim buffered.'.
      CATCH cx_sy_open_sql_db.
        rs_result-message = 'Cancellation claim database operation failed.'.
    ENDTRY.
  ENDMETHOD.


  METHOD complete.
    CLEAR rs_result.

    "==================================================
    " STEP 01 - Mandatory isolated test guard
    "==================================================
    IF is_test_allowed(
         im_bukrs = is_claim-bukrs
         im_docno = is_claim-docno
         im_year  = is_claim-doc_year
         im_type  = CONV #( is_claim-doc_type )
       ) <> abap_true.
      rs_result-message =
        'Cancellation completion is disabled.'.
      RETURN.
    ENDIF.
    rs_result = complete_core( is_claim = is_claim is_http = is_http ).
  ENDMETHOD.


  METHOD complete_core.
    CLEAR rs_result.
    TRY.

        "==============================================
        " STEP 02 - Read existing processing claim
        "==============================================
        SELECT SINGLE *
          FROM zteinv_rcm_can
          WHERE bukrs    = @is_claim-bukrs
            AND docno    = @is_claim-docno
            AND doc_year = @is_claim-doc_year
            AND doc_type = @is_claim-doc_type
          INTO @DATA(ls_saved).
        IF sy-subrc <> 0.
          rs_result-message =
            'Cancellation claim not found.'.
          RETURN.
        ENDIF.

        "==============================================
        " STEP 03 - Validate unchanged before-image
        "==============================================
        IF ls_saved-req_status <> gc_processing
           OR ls_saved-attempt_count <> 1
           OR ls_saved <> is_claim.
          rs_result-message =
            'Cancellation claim is no longer valid.'.
          RETURN.
        ENDIF.

        "==============================================
        " STEP 04 - Map cancellation provider response
        "==============================================
        DATA(ls_mapping) =
          zcl_einv_rcm_cancel_map=>map_response(
            im_expected_irn =
              CONV string( ls_saved-irn )
            is_http = is_http
          ).

        "==============================================
        " STEP 05 - Prepare conservative final outcome
        "==============================================
        DATA(ls_final) = ls_saved.
        CASE ls_mapping-outcome.
          WHEN 'E'.
            IF is_http-post_attempted <> abap_false.
              rs_result-message =
                'Inconsistent cancellation error outcome.'.
              RETURN.
            ENDIF.
            ls_final-req_status = gc_prep_error.
          WHEN 'U'.
            ls_final-req_status = gc_unknown.
          WHEN OTHERS.
            rs_result-message =
              'Cancellation outcome is not permitted.'.
            RETURN.
        ENDCASE.
        ls_final-post_attempted =
          is_http-post_attempted.
        ls_final-http_code =
          is_http-http_code.
        ls_final-candidate_valid =
          ls_mapping-candidate_valid.
        ls_final-cancel_date =
          ls_mapping-cancel_date.
        ls_final-error_code =
          ls_mapping-error_code.
        ls_final-message =
          ls_mapping-message.
        ls_final-changed_by =
          cl_abap_context_info=>get_user_technical_name( ).
        ls_final-changed_date =
          cl_abap_context_info=>get_system_date( ).
        ls_final-changed_time =
          cl_abap_context_info=>get_system_time( ).

        "==============================================
        " STEP 06 - Conditional status update
        "
        " Only the original PROCESSING claim can
        " transition to a terminal outcome.
        "==============================================
        UPDATE zteinv_rcm_can
          SET req_status      = @ls_final-req_status,
              post_attempted  = @ls_final-post_attempted,
              http_code       = @ls_final-http_code,
              candidate_valid = @ls_final-candidate_valid,
              cancel_date     = @ls_final-cancel_date,
              error_code      = @ls_final-error_code,
              message         = @ls_final-message,
              changed_by      = @ls_final-changed_by,
              changed_date    = @ls_final-changed_date,
              changed_time    = @ls_final-changed_time
          WHERE bukrs         = @ls_saved-bukrs
            AND docno         = @ls_saved-docno
            AND doc_year      = @ls_saved-doc_year
            AND doc_type      = @ls_saved-doc_type
            AND irn           = @ls_saved-irn
            AND req_status    = @gc_processing
            AND attempt_count = 1.
        IF sy-subrc <> 0
           OR sy-dbcnt <> 1.
          rs_result-message =
            'Cancellation completion update rejected.'.
          RETURN.
        ENDIF.
        rs_result-success = abap_true.
        rs_result-claim   = ls_final.
        rs_result-message =
          'Cancellation outcome prepared for commit.'.
      CATCH cx_sy_open_sql_db.
        rs_result-message =
          'Cancellation completion database operation failed.'.
    ENDTRY.

    "==================================================
    " IMPORTANT
    "
    " No update to ZEI_INVREFNUM.
    " No overwrite of generation request.
    " No overwrite of original JSON.
    " No HTTP execution.
    " No COMMIT or ROLLBACK inside this method.
    "==================================================
  ENDMETHOD.


  METHOD save_confirmed_test.
    CLEAR rs_result.

    "==================================================
    " STEP 01 - Mandatory isolated execution guard
    "==================================================
    IF gv_confirmed_test_active <> abap_true
       OR is_test_allowed(
            im_bukrs = is_claim-bukrs
            im_docno = is_claim-docno
            im_year  = is_claim-doc_year
            im_type  = CONV #( is_claim-doc_type )
          ) <> abap_true.
      rs_result-message =
        'Confirmed cancellation persistence is disabled.'.
      RETURN.
    ENDIF.
    TRY.

        "==============================================
        " STEP 02 - Read persisted cancellation claim
        "==============================================
        SELECT SINGLE *
          FROM zteinv_rcm_can
          WHERE bukrs    = @is_claim-bukrs
            AND docno    = @is_claim-docno
            AND doc_year = @is_claim-doc_year
            AND doc_type = @is_claim-doc_type
          INTO @DATA(ls_saved).
        IF sy-subrc <> 0.
          rs_result-message =
            'Cancellation claim not found.'.
          RETURN.
        ENDIF.
        IF ls_saved <> is_claim
           OR ls_saved-req_status <> gc_processing
           OR ls_saved-attempt_count <> 1.
          rs_result-message =
            'Cancellation claim before-image mismatch.'.
          RETURN.
        ENDIF.

        "==============================================
        " STEP 03 - Validate successful generation
        "==============================================
        SELECT SINGLE *
          FROM zteinv_rcm_req
          WHERE bukrs    = @ls_saved-bukrs
            AND docno    = @ls_saved-docno
            AND doc_year = @ls_saved-doc_year
            AND doc_type = @ls_saved-doc_type
          INTO @DATA(ls_generation).
        IF sy-subrc <> 0.
          rs_result-message =
            'Original generation request not found.'.
          RETURN.
        ENDIF.
        IF ls_generation-proc_mode <> 'P'
           OR ls_generation-req_status <> 'SUCCESS'
           OR ls_generation-attempt_count <> 1
           OR ls_generation-gstin <> ls_saved-gstin.
          rs_result-message =
            'Original generation request is invalid.'.
          RETURN.
        ENDIF.

        "==============================================
        " STEP 04 - Read original active IRN
        "==============================================
        SELECT *
          FROM zei_invrefnum
          WHERE bukrs    = @ls_saved-bukrs
            AND docno    = @ls_saved-docno
            AND doc_year = @ls_saved-doc_year
            AND doc_type = @ls_saved-doc_type
          INTO TABLE @DATA(lt_irn).
        IF lines( lt_irn ) <> 1.
          rs_result-message =
            'Existing IRN is missing or not unique.'.
          RETURN.
        ENDIF.
        DATA(ls_irn) = lt_irn[ 1 ].
        IF ls_irn-irn_status <> 'ACT'
           OR ls_irn-irn <> ls_saved-irn
           OR ls_irn-cancel_date IS NOT INITIAL
           OR ls_irn-ack_no IS INITIAL
           OR ls_irn-ack_date IS INITIAL
           OR ls_irn-bupla IS INITIAL
           OR ls_irn-bupla <> ls_generation-bupla
           OR ls_irn-odn <> ls_generation-odn
           OR ls_irn-odn_date <> ls_generation-odn_date.
          rs_result-message =
            'Original active IRN validation failed.'.
          RETURN.
        ENDIF.

        "==============================================
        " STEP 05 - Validate synthetic provider response
        "
        " CONTRACT_UNVERIFIED is accepted here only
        " to test isolated database persistence.
        "
        " NEVER use this rule for productive execution.
        "==============================================
        DATA(ls_mapping) =
          zcl_einv_rcm_cancel_map=>map_response(
            im_expected_irn =
              CONV string( ls_saved-irn )
            is_http = is_http
          ).
        IF ls_mapping-outcome <> 'U'
           OR ls_mapping-candidate_valid <> abap_true
           OR ls_mapping-error_code <> 'CONTRACT_UNVERIFIED'
           OR ls_mapping-cancel_date IS INITIAL
           OR is_http-post_attempted <> abap_true.
          rs_result-message =
            'Synthetic cancellation candidate is invalid.'.
          RETURN.
        ENDIF.
        IF to_lower( ls_mapping-irn ) <>
           to_lower( CONV string( ls_saved-irn ) ).
          rs_result-message =
            'Cancellation response IRN mismatch.'.
          RETURN.
        ENDIF.

        "==============================================
        " STEP 06 - Validate target cancellation date
        "
        " Prevent silent truncation of timestamp.
        "==============================================
        DATA lv_cancel_date
          TYPE zei_invrefnum-cancel_date.
        lv_cancel_date = ls_mapping-cancel_date.
        IF CONV string( lv_cancel_date ) <>
           ls_mapping-cancel_date.
          rs_result-message =
            'Cancellation timestamp does not fit IRN table.'.
          RETURN.
        ENDIF.

        "==============================================
        " STEP 07 - Prepare final cancellation request
        " Cancellation audit stays in ZTEINV_RCM_CAN.
        " Preserve the original generation log.
        "==============================================
        DATA(ls_final) = ls_saved.
        ls_final-req_status      = gc_cancelled.
        ls_final-post_attempted  = abap_true.
        ls_final-http_code       = is_http-http_code.
        ls_final-candidate_valid = abap_true.
        ls_final-cancel_date     = ls_mapping-cancel_date.
        CLEAR ls_final-error_code.
        ls_final-message =
          'Unit test: IRN cancelled successfully.'.
        ls_final-changed_by =
          cl_abap_context_info=>get_user_technical_name( ).
        ls_final-changed_date =
          cl_abap_context_info=>get_system_date( ).
        ls_final-changed_time =
          cl_abap_context_info=>get_system_time( ).

        "==============================================
        " STEP 08 - Begin atomic database writes
        "
        " Caller must roll back on any subsequent error.
        "==============================================
        rs_result-rollback_required = abap_true.

        "==============================================
        " WRITE 01 - Update existing IRN
        "
        " Preserve original generation details.
        "==============================================
        UPDATE zei_invrefnum
          SET irn_status  = 'CAN',
              cancel_date = @lv_cancel_date
          WHERE bukrs      = @ls_irn-bukrs
            AND docno      = @ls_irn-docno
            AND doc_year   = @ls_irn-doc_year
            AND doc_type   = @ls_irn-doc_type
            AND version    = @ls_irn-version
            AND irn        = @ls_irn-irn
            AND irn_status = 'ACT'
            AND cancel_date = @ls_irn-cancel_date.
        IF sy-subrc <> 0
           OR sy-dbcnt <> 1.
          rs_result-message =
            'IRN cancellation update failed.'.
          RETURN.
        ENDIF.
        rs_result-irn_written = abap_true.

        "==============================================
        " Private fault injection 01
        " After actual isolated IRN update
        "==============================================
        IF gv_confirmed_fault_at = '1'.
          CLEAR gv_confirmed_fault_at.
          rs_result-message =
            'Unit test: simulated failure after IRN update.'.
          RETURN.
        ENDIF.

        "==============================================
        " WRITE 02 - Finalize cancellation request and audit
        "==============================================
        UPDATE zteinv_rcm_can
          SET req_status      = @ls_final-req_status,
              post_attempted  = @ls_final-post_attempted,
              http_code       = @ls_final-http_code,
              candidate_valid = @ls_final-candidate_valid,
              cancel_date     = @ls_final-cancel_date,
              error_code      = @ls_final-error_code,
              message         = @ls_final-message,
              changed_by      = @ls_final-changed_by,
              changed_date    = @ls_final-changed_date,
              changed_time    = @ls_final-changed_time
          WHERE bukrs         = @ls_saved-bukrs
            AND docno         = @ls_saved-docno
            AND doc_year      = @ls_saved-doc_year
            AND doc_type      = @ls_saved-doc_type
            AND irn           = @ls_saved-irn
            AND req_status    = @gc_processing
            AND attempt_count = 1.
        IF sy-subrc <> 0
           OR sy-dbcnt <> 1.
          rs_result-message =
            'Cancellation request completion failed.'.
          RETURN.
        ENDIF.
        rs_result-claim_written = abap_true.

        "==============================================
        " Private fault injection 02
        " Both isolated writes executed; fail before commit.
        "==============================================
        IF gv_confirmed_fault_at = '2'.
          CLEAR gv_confirmed_fault_at.
          rs_result-message =
            'Unit test: simulated failure after claim update.'.
          RETURN.
        ENDIF.

        "==============================================
        " STEP 09 - Both database writes successful
        "==============================================
        rs_result-success = abap_true.
        rs_result-rollback_required = abap_false.
        rs_result-message =
          'Cancellation database operations successful.'.
      CATCH cx_root.
        rs_result-success = abap_false.
        rs_result-message =
          'Cancellation persistence operation failed.'.
    ENDTRY.

    "==================================================
    " IMPORTANT
    "
    " No COMMIT WORK
    " No ROLLBACK WORK
    " No COMMIT ENTITIES
    " No HTTP execution
    "
    " ZTSD_EI_LOG remains unchanged.
    " Generation request remains unchanged.
    " Original invoice JSON remains unchanged.
    "==================================================
  ENDMETHOD.


  METHOD run_productive.
    CLEAR rs_result.
    rs_result-request_status = 'BLOCKED'.

    "No test flag, synthetic response or bypass is accepted here.
    "The real policy gate remains closed until the required controls
    "are implemented. Return before SQL writes or commits.
    DATA(lv_blocker) = zcl_einv_rcm_cancel=>get_live_blocker(
      im_bukrs = im_bukrs
      im_docno = im_docno
      im_year  = im_year
      im_type  = im_type ).
    IF lv_blocker IS NOT INITIAL.
      rs_result-message = lv_blocker.
      RETURN.
    ENDIF.

    DATA lv_owns_luw TYPE abap_bool.
    TRY.
        "1. Read original generation request and active IRN.
        DATA(ls_prepared) = zcl_einv_rcm_cancel=>prepare_cancel(
          im_bukrs   = im_bukrs
          im_docno   = im_docno
          im_year    = im_year
          im_type    = im_type
          im_reason  = im_reason
          im_remarks = im_remarks ).
        IF ls_prepared-success <> abap_true.
          rs_result-message = ls_prepared-message.
          RETURN.
        ENDIF.

        DATA(ls_window) = zcl_einv_rcm_cancel=>check_live_window(
          ls_prepared-ack_date ).
        IF ls_window-allowed <> abap_true.
          rs_result-message = ls_window-message.
          RETURN.
        ENDIF.

        "2. Acquire unique cancellation claim using existing core.
        "This method must be the sole owner of its SAP LUW.
        lv_owns_luw = abap_true.
        DATA(ls_claim_result) = claim_core(
          im_bukrs   = im_bukrs
          im_docno   = im_docno
          im_year    = im_year
          im_type    = im_type
          im_reason  = im_reason
          im_remarks = im_remarks ).
        IF ls_claim_result-success <> abap_true.
          ROLLBACK WORK.
          CLEAR lv_owns_luw.
          rs_result-message = ls_claim_result-message.
          RETURN.
        ENDIF.
        DATA(ls_claim) = ls_claim_result-claim.
        IF CONV string( ls_claim-irn ) <> ls_prepared-irn
           OR CONV string( ls_claim-gstin ) <> ls_prepared-gstin.
          ROLLBACK WORK.
          CLEAR lv_owns_luw.
          rs_result-message = 'Cancellation identity changed before commit.'.
          RETURN.
        ENDIF.

        "3. Commit and reread the exact claim before HTTP.
        "No implicit retry if the commit or readback is uncertain.
        rs_result-request_status = 'UNKNOWN'.
        COMMIT WORK AND WAIT.
        DATA(lv_commit_rc) = sy-subrc.
        CLEAR lv_owns_luw.
        IF lv_commit_rc <> 0.
          rs_result-message = 'Claim commit uncertain. Refresh and reconcile.'.
          RETURN.
        ENDIF.
        SELECT SINGLE * FROM zteinv_rcm_can
          WHERE bukrs    = @im_bukrs
            AND docno    = @im_docno
            AND doc_year = @im_year
            AND doc_type = @im_type
          INTO @DATA(ls_saved).
        IF sy-subrc <> 0 OR ls_saved <> ls_claim.
          rs_result-message = 'Claim readback failed. No POST attempted.'.
          RETURN.
        ENDIF.
        rs_result-claim_committed = abap_true.
        rs_result-request_status = gc_processing.

        "4. Execute the private HTTP adapter exactly once.
        "Only persisted reason/remarks and the committed key are used.
        "Adapter revalidates identity, eligibility and claim before POST.
        DATA(ls_http) = zcl_einv_rcm_cancel=>submit_http(
          im_bukrs   = ls_saved-bukrs
          im_docno   = ls_saved-docno
          im_year    = ls_saved-doc_year
          im_type    = CONV #( ls_saved-doc_type )
          im_reason  = CONV string( ls_saved-cancel_reason )
          im_remarks = CONV string( ls_saved-cancel_remarks )
          is_claim   = ls_saved ).
        rs_result-post_attempted = ls_http-post_attempted.

        "If a policy gate closes after the committed claim, there
        "was no POST. Record preparation failure, not success.
        IF ls_http-status = 'B' AND ls_http-post_attempted = abap_false.
          ls_http-status = 'E'.
        ENDIF.

        "5. Complete conservative outcome in a new database LUW.
        "Do NOT promote CONTRACT_UNVERIFIED to CAN.
        lv_owns_luw = abap_true.
        DATA(ls_final) = complete_core(
          is_claim = ls_saved
          is_http  = ls_http ).
        IF ls_final-success <> abap_true.
          ROLLBACK WORK.
          CLEAR lv_owns_luw.
          rs_result-message = 'Completion failed. Reconcile existing claim; do not retry.'.
          RETURN.
        ENDIF.

        rs_result-request_status = 'UNKNOWN'.
        COMMIT WORK AND WAIT.
        lv_commit_rc = sy-subrc.
        CLEAR lv_owns_luw.
        IF lv_commit_rc <> 0.
          rs_result-message = 'Result commit uncertain. Refresh and reconcile.'.
          RETURN.
        ENDIF.
        SELECT SINGLE * FROM zteinv_rcm_can
          WHERE bukrs    = @im_bukrs
            AND docno    = @im_docno
            AND doc_year = @im_year
            AND doc_type = @im_type
          INTO @DATA(ls_final_saved).
        IF sy-subrc <> 0 OR ls_final_saved <> ls_final-claim.
          rs_result-message = 'Result readback failed. Refresh and reconcile.'.
          RETURN.
        ENDIF.
        rs_result-result_committed = abap_true.
        rs_result-request_status = ls_final_saved-req_status.
        rs_result-message = CONV string( ls_final_saved-message ).

      CATCH cx_root.
        IF lv_owns_luw = abap_true.
          ROLLBACK WORK.
        ENDIF.
        "Do not advertise BLOCKED once writes/HTTP may have begun.
        "A durable claim, if present, is never deleted here.
        rs_result-request_status = 'UNKNOWN'.
        rs_result-message = 'Cancellation worker interrupted. Refresh and reconcile; do not retry.'.
    ENDTRY.
  ENDMETHOD.
ENDCLASS.
