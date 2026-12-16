CLASS lhc_rcminvoice DEFINITION DEFERRED.
CLASS lsc_rcm_cancel DEFINITION DEFERRED.
CLASS ltc_rcm_claim_scope DEFINITION DEFERRED.
CLASS zbp_i_billing_inv_rcm DEFINITION
  LOCAL FRIENDS lhc_rcminvoice ltc_rcm_claim_scope lsc_rcm_cancel.

CLASS lhc_rcminvoice DEFINITION
  INHERITING FROM cl_abap_behavior_handler.
  PRIVATE SECTION.
    METHODS get_instance_features
      FOR INSTANCE FEATURES
      IMPORTING keys
                  REQUEST requested_features
                  FOR rcminvoice
      RESULT    result.
    METHODS read
      FOR READ
      IMPORTING keys
                  FOR READ rcminvoice
      RESULT    result.
    METHODS lock
      FOR LOCK
      IMPORTING keys
                  FOR LOCK rcminvoice.
    METHODS json FOR MODIFY
      IMPORTING keys   FOR ACTION rcminvoice~json
      RESULT    result.
    METHODS createirn
      FOR MODIFY
      IMPORTING keys
                  FOR ACTION rcminvoice~createirn.
    METHODS claimirn
      FOR MODIFY
      IMPORTING keys   FOR ACTION rcminvoice~claimirn
      RESULT    result.

    METHODS dispatchirn FOR MODIFY
      IMPORTING keys   FOR ACTION rcminvoice~dispatchirn
      RESULT    result.

    METHODS recoverirn FOR MODIFY
      IMPORTING keys   FOR ACTION rcminvoice~recoverirn
      RESULT    result.

    METHODS submit_irn_for_document
      IMPORTING
        im_bukrs    TYPE bukrs
        im_docno    TYPE zei_j_1ig_docno
        im_year     TYPE gjahr
        iv_recovery TYPE abap_bool
      EXPORTING
        ev_type     TYPE zei_invrefnum-doc_type
        es_result   TYPE zcl_einv_rcm_result_tx=>ty_dispatch_result.

    METHODS cirn
      FOR MODIFY
      IMPORTING keys
                  FOR ACTION rcminvoice~cirn.
    METHODS dispatchcancelirn FOR MODIFY
      IMPORTING keys   FOR ACTION rcminvoice~dispatchcancelirn
      RESULT    result.

    METHODS recovercancelirn FOR MODIFY
      IMPORTING keys   FOR ACTION rcminvoice~recovercancelirn
      RESULT    result.

    METHODS cancel_for_document
      IMPORTING
        im_bukrs   TYPE bukrs
        im_docno   TYPE zei_j_1ig_docno
        im_year    TYPE gjahr
        iv_purpose TYPE c
        iv_reason  TYPE string OPTIONAL
        iv_remarks TYPE string OPTIONAL
      EXPORTING
        ev_type    TYPE zei_invrefnum-doc_type
        es_result  TYPE zcl_einv_rcm_cancel_tx=>ty_rap_result.

    METHODS stagesimulation FOR MODIFY
      IMPORTING keys FOR ACTION rcminvoice~stagesimulation.
    "Read-only cancellation eligibility, shared by feature control and CIRN.
    METHODS get_cancel_error
      IMPORTING
        is_document     TYPE zi_billing_inv_rcm
      RETURNING
        VALUE(rv_error) TYPE string.

ENDCLASS.
CLASS lhc_rcminvoice IMPLEMENTATION.
  METHOD read.
    LOOP AT keys INTO DATA(ls_key).
      SELECT SINGLE *
        FROM zi_billing_inv_rcm
        WHERE billingdocument = @ls_key-billingdocument
          AND companycode     = @ls_key-companycode
          AND fiscalyear      = @ls_key-fiscalyear
        INTO @DATA(ls_document).
      IF sy-subrc = 0.
        APPEND VALUE #(
          BASE CORRESPONDING #( ls_document )
          %tky = ls_key-%tky
        ) TO result.
      ELSE.
        APPEND VALUE #(
          %tky = ls_key-%tky
          %fail-cause = if_abap_behv=>cause-not_found
        ) TO failed-rcminvoice.
        APPEND VALUE #(
          %tky = ls_key-%tky
          %msg = new_message_with_text(
            severity = if_abap_behv_message=>severity-error
            text = |Finance document { ls_key-billingdocument } not found.|
          )
        ) TO reported-rcminvoice.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.
  METHOD lock.
    DATA:
      ls_lock_key  TYPE zteinv_rcm_req,
      lt_doc_types TYPE STANDARD TABLE OF
        zteinv_rcm_req-doc_type WITH EMPTY KEY.
    LOOP AT keys INTO DATA(ls_key).
      CLEAR:
        ls_lock_key,
        lt_doc_types.
      "==================================================
      " STEP 01 - Determine document type
      "==================================================
      SELECT DISTINCT billingdocumenttype
   FROM zi_billing_inv_rcm
   WHERE companycode     = @ls_key-companycode
     AND billingdocument = @ls_key-billingdocument
     AND fiscalyear      = @ls_key-fiscalyear
   INTO TABLE @lt_doc_types
   OPTIONS PRIVILEGED ACCESS.
      IF lines( lt_doc_types ) <> 1.
        APPEND VALUE #(
          %key = CORRESPONDING #( ls_key )
          %fail-cause = COND #(
  WHEN lt_doc_types IS INITIAL
  THEN if_abap_behv=>cause-not_found
  ELSE if_abap_behv=>cause-locked
)
        ) TO failed-rcminvoice.
        APPEND VALUE #(
          %key = CORRESPONDING #( ls_key )
          %msg = new_message_with_text(
            severity =
              if_abap_behv_message=>severity-error
            text =
              'Document could not be uniquely identified.'
          )
        ) TO reported-rcminvoice.
        CONTINUE.
      ENDIF.
      "==================================================
      " STEP 02 - Prepare complete lock key
      "==================================================
      ls_lock_key-client   = sy-mandt.
      ls_lock_key-bukrs    = ls_key-companycode.
      ls_lock_key-docno    = ls_key-billingdocument.
      ls_lock_key-doc_year = ls_key-fiscalyear.
      ls_lock_key-doc_type = lt_doc_types[ 1 ].
      "==================================================
      " STEP 03 - Acquire exclusive enqueue lock
      "==================================================
      TRY.
          DATA(lo_lock) =
            cl_abap_lock_object_factory=>get_instance(
              iv_name = 'EZ_EINV_RCM_REQ'
            ).
          lo_lock->enqueue(
            it_parameter = VALUE #(
              ( name  = 'CLIENT'
                value = REF #( ls_lock_key-client ) )
              ( name  = 'BUKRS'
                value = REF #( ls_lock_key-bukrs ) )
              ( name  = 'DOCNO'
                value = REF #( ls_lock_key-docno ) )
              ( name  = 'DOC_YEAR'
                value = REF #( ls_lock_key-doc_year ) )
              ( name  = 'DOC_TYPE'
                value = REF #( ls_lock_key-doc_type ) )
            )
          ).
          "Lock acquired successfully.
          "Do not explicitly release it here.
          "================================================
          " STEP 04 - Document locked by another session
          "================================================
        CATCH cx_abap_foreign_lock.
          APPEND VALUE #(
            %key = CORRESPONDING #( ls_key )
            %fail-cause =
              if_abap_behv=>cause-locked
          ) TO failed-rcminvoice.
          APPEND VALUE #(
            %key = CORRESPONDING #( ls_key )
            %msg = new_message_with_text(
              severity =
                if_abap_behv_message=>severity-error
              text =
                'Document is being processed by another user.'
            )
          ) TO reported-rcminvoice.
          "================================================
          " STEP 05 - Technical lock failure
          "================================================
        CATCH cx_abap_lock_failure.
          APPEND VALUE #(
            %key = CORRESPONDING #( ls_key )
           %fail-cause = if_abap_behv=>cause-locked
          ) TO failed-rcminvoice.
          APPEND VALUE #(
            %key = CORRESPONDING #( ls_key )
            %msg = new_message_with_text(
              severity =
                if_abap_behv_message=>severity-error
              text =
                'Unable to acquire document processing lock.'
            )
          ) TO reported-rcminvoice.
      ENDTRY.
    ENDLOOP.
  ENDMETHOD.

  METHOD get_instance_features.

    DATA ls_document TYPE zi_billing_inv_rcm.

    LOOP AT keys INTO DATA(ls_key).

      CLEAR ls_document.

      SELECT SINGLE
             billingdocumenttype,
             einvoicedocumenttype,
             irnstatus1,
             irnrecordcount,
             businessplace,
             businessplacecount,
             suppliercount,
             irnbusinessplace,
             irn,
             ackno,
             ackdate,
             canceldate,
             rcmrequeststatus,
             rcmrequestmode,
             rcmattemptcount,
             rcmcancelstatus
        FROM zi_billing_inv_rcm
        WHERE billingdocument = @ls_key-billingdocument
          AND companycode     = @ls_key-companycode
          AND fiscalyear      = @ls_key-fiscalyear
        INTO CORRESPONDING FIELDS OF @ls_document.

      DATA(lv_found) = xsdbool( sy-subrc = 0 ).

      DATA(lv_json)       = if_abap_behv=>fc-o-disabled.
      DATA(lv_create_irn) = if_abap_behv=>fc-o-disabled.
      DATA(lv_cancel_irn) = if_abap_behv=>fc-o-disabled.

      IF lv_found = abap_true.

        "Preserve the latest supplied initial-generation feature rules.
        IF ( ls_document-billingdocumenttype = 'RE'
  OR ls_document-billingdocumenttype = 'VI'
  OR ls_document-billingdocumenttype = 'RR'
  OR ls_document-billingdocumenttype = 'VN' )
   AND ( ls_document-einvoicedocumenttype = 'INV'
      OR ls_document-einvoicedocumenttype = 'CRN' )
   AND ls_document-businessplacecount = 1
   AND ls_document-businessplace IS NOT INITIAL
   AND ls_document-suppliercount = 1
   AND ls_document-irnstatus1 = 'Pending'
   AND ls_document-irnrecordcount = 0.
          lv_json = if_abap_behv=>fc-o-enabled.

          IF ls_document-rcmrequeststatus = 'NOT_QUEUED'.
            lv_create_irn = if_abap_behv=>fc-o-enabled.
          ENDIF.

        ENDIF.

        "Dialog eligibility only; CIRN still fails closed.
        IF get_cancel_error( ls_document ) IS INITIAL.
          lv_cancel_irn = if_abap_behv=>fc-o-enabled.
        ENDIF.

      ENDIF.

      APPEND VALUE #(
        %tky = ls_key-%tky
        %action-json      = lv_json
        %action-createirn = lv_create_irn
        %action-cirn      = lv_cancel_irn
      ) TO result.

    ENDLOOP.

  ENDMETHOD.

  METHOD get_cancel_error.

    CLEAR rv_error.

    "Cancellation eligibility for RCM invoices and credit notes
    IF is_document-einvoicedocumenttype <> 'INV'
       AND is_document-einvoicedocumenttype <> 'CRN'.
      rv_error = 'Cancellation requires an RCM INV or CRN document.'.
      RETURN.
    ENDIF.

    IF is_document-billingdocumenttype <> 'RE'
       AND is_document-billingdocumenttype <> 'VI'
       AND is_document-billingdocumenttype <> 'RR'
       AND is_document-billingdocumenttype <> 'VN'.
      rv_error = 'Unsupported RCM cancellation document type.'.
      RETURN.
    ENDIF.

    IF is_document-irnstatus1 <> 'Active'
       OR is_document-irnrecordcount <> 1
       OR is_document-irn IS INITIAL
       OR is_document-ackno IS INITIAL
       OR is_document-ackdate IS INITIAL
       OR is_document-canceldate IS NOT INITIAL.
      rv_error = 'A unique active IRN with acknowledgment is required.'.
      RETURN.
    ENDIF.

    IF is_document-businessplacecount <> 1
       OR is_document-businessplace IS INITIAL
       OR is_document-suppliercount <> 1
       OR is_document-irnbusinessplace <> is_document-businessplace.
      rv_error = 'Original IRN business place is not consistent.'.
      RETURN.
    ENDIF.

    IF is_document-rcmrequeststatus <> 'SUCCESS'
       OR is_document-rcmrequestmode <> 'P'
       OR is_document-rcmattemptcount <> 1.
      rv_error = 'Successful productive RCM generation request required.'.
      RETURN.
    ENDIF.

    IF is_document-rcmcancelstatus <> 'NOT_QUEUED'.
      rv_error = 'A cancellation request already exists; review its status.'.
      RETURN.
    ENDIF.

    "The worker rechecks the statutory window and provider release controls.

    "Validate the statutory cancellation window
    DATA lv_now TYPE timestamp.
    GET TIME STAMP FIELD lv_now.

    DATA(ls_window) =
      zcl_einv_rcm_cancel_check=>check_window(
        im_ack_date = CONV string( is_document-ackdate )
        im_ack_zone = 'IST'
        im_now_utc  = lv_now ).

    IF ls_window-allowed <> abap_true.
      rv_error = ls_window-message.
      RETURN.
    ENDIF.

  ENDMETHOD.

  METHOD json.
    DATA:
      lv_json    TYPE string,
      lv_status  TYPE c LENGTH 1,
      lv_message TYPE string.
    DATA(lo_rcm) = NEW zcl_einv_rcm( ).
    LOOP AT keys INTO DATA(ls_key).
      CLEAR:
        lv_json,
        lv_status,
        lv_message.
      "--------------------------------------------------
      " Generate complete RCM JSON
      "--------------------------------------------------
      TRY.
          lo_rcm->create_full_json_preview(
            EXPORTING
              im_bukrs   = ls_key-companycode
              im_docno   = ls_key-billingdocument
              im_year    = ls_key-fiscalyear
            IMPORTING
              ev_json    = lv_json
              ev_status  = lv_status
              ev_message = lv_message
          ).
        CATCH cx_root.
          CLEAR lv_json.
          lv_status = zcl_einv_rcm=>gc_error.
          lv_message =
            'Technical error during RCM JSON generation.'.
      ENDTRY.
      "--------------------------------------------------
      " Handle unsuccessful JSON generation
      "--------------------------------------------------
      IF lv_status <> zcl_einv_rcm=>gc_success
         OR lv_json IS INITIAL.
        IF lv_message IS INITIAL.
          lv_message =
            'RCM JSON could not be generated.'.
        ENDIF.
        APPEND VALUE #(
          %tky        = ls_key-%tky
          %cid        = ls_key-%cid_ref
          %fail-cause = if_abap_behv=>cause-unspecific
          %action-json = if_abap_behv=>mk-on
        ) TO failed-rcminvoice.
        APPEND VALUE #(
          %tky         = ls_key-%tky
          %cid         = ls_key-%cid_ref
          %action-json = if_abap_behv=>mk-on
          %msg = new_message_with_text(
            severity =
              if_abap_behv_message=>severity-error
            text = lv_message
          )
        ) TO reported-rcminvoice.
        CONTINUE.
      ENDIF.
      "--------------------------------------------------
      " Return complete generated JSON
      "--------------------------------------------------
      APPEND VALUE #(
        %tky     = ls_key-%tky
        %cid_ref = ls_key-%cid_ref
        %param = VALUE #(
          status      = lv_status
          message     = lv_message
          jsonpayload = lv_json
        )
      ) TO result.
      "--------------------------------------------------
      " Report successful execution
      "--------------------------------------------------
      APPEND VALUE #(
        %tky         = ls_key-%tky
        %cid         = ls_key-%cid_ref
        %action-json = if_abap_behv=>mk-on
        %msg = new_message_with_text(
          severity =
            if_abap_behv_message=>severity-success
          text =
            'RCM JSON preview generated successfully.'
        )
      ) TO reported-rcminvoice.
    ENDLOOP.
  ENDMETHOD.
  METHOD createirn.
    DATA:
      ls_result  TYPE zcl_einv_rcm_request=>ty_result,
      lv_message TYPE string.
    DATA(lo_request) = NEW zcl_einv_rcm_request( ).
    LOOP AT keys INTO DATA(ls_key).
      CLEAR:
        ls_result,
        lv_message.
      TRY.
          "============================================
          " STEP 01 - Productive processing restriction
          "============================================
          IF zcl_einv_rcm_request=>is_productive_enabled( )
               <> abap_true.
            ls_result-status =
              zcl_einv_rcm_request=>gc_error.
            ls_result-message =
              'Productive IRN processing is disabled.'.
          ELSE.
            "==========================================
            " STEP 02 - Stage productive request
            "
            " Performs document validation,
            " JSON generation and duplicate checking.
            "==========================================
            ls_result = lo_request->stage_productive(
              im_bukrs = ls_key-companycode
              im_docno = ls_key-billingdocument
              im_year  = ls_key-fiscalyear
            ).
          ENDIF.
        CATCH cx_root.
          ls_result-status =
            zcl_einv_rcm_request=>gc_error.
          ls_result-message =
            'IRN request staging failed.'.
      ENDTRY.
      "==============================================
      " STEP 03 - Report request staging result
      "==============================================
      CASE ls_result-status.
        WHEN zcl_einv_rcm_request=>gc_success.
          APPEND VALUE #(
            %tky = ls_key-%tky
            %cid = ls_key-%cid_ref
            %op-%action-createirn =
              if_abap_behv=>mk-on
            %msg = new_message_with_text(
              severity =
                if_abap_behv_message=>severity-success
              text =
                'IRN request staged for processing.'
            )
          ) TO reported-rcminvoice.
        WHEN zcl_einv_rcm_request=>gc_duplicate.
          APPEND VALUE #(
            %tky = ls_key-%tky
            %cid = ls_key-%cid_ref
            %op-%action-createirn =
              if_abap_behv=>mk-on
            %msg = new_message_with_text(
              severity =
                if_abap_behv_message=>severity-information
              text =
                'IRN request already queued.'
            )
          ) TO reported-rcminvoice.
        WHEN OTHERS.
          lv_message = ls_result-message.
          IF lv_message IS INITIAL.
            lv_message =
              'IRN request could not be staged.'.
          ENDIF.
          APPEND VALUE #(
            %tky = ls_key-%tky
            %cid = ls_key-%cid_ref
            %fail-cause =
              if_abap_behv=>cause-unspecific
            %op-%action-createirn =
              if_abap_behv=>mk-on
          ) TO failed-rcminvoice.
          APPEND VALUE #(
            %tky = ls_key-%tky
            %cid = ls_key-%cid_ref
            %op-%action-createirn =
              if_abap_behv=>mk-on
            %msg = new_message_with_text(
              severity =
                if_abap_behv_message=>severity-error
              text = lv_message
            )
          ) TO reported-rcminvoice.
      ENDCASE.
    ENDLOOP.
    "==================================================
    " IMPORTANT
    "
    " No actual HTTP execution
    " No COMMIT WORK
    " No COMMIT ENTITIES
    " No ROLLBACK WORK
    " No ROLLBACK ENTITIES
    "
    " Request persistence is controlled by RAP.
    "==================================================
  ENDMETHOD.

  METHOD claimirn.

    DATA ls_claim TYPE zcl_einv_rcm_result_tx=>ty_claim_result.

    LOOP AT keys INTO DATA(ls_key).

      CLEAR ls_claim.
      DATA lv_type TYPE zei_invrefnum-doc_type.
      CLEAR lv_type.

      IF lines( keys ) <> 1.
        ls_claim-outcome = 'INVALID_KEY'.
        ls_claim-message = 'Claim one invoice per RAP request.'.
      ELSEIF ls_key-companycode IS INITIAL
          OR ls_key-billingdocument IS INITIAL
          OR ls_key-fiscalyear IS INITIAL.
        ls_claim-outcome = 'INVALID_KEY'.
        ls_claim-message = 'Incomplete accounting document identity.'.
      ELSEIF zcl_einv_rcm_request=>is_productive_enabled( ) <> abap_true
          OR zcl_einv_rcm=>is_live_irn_enabled( ) <> abap_true.
        ls_claim-outcome = 'BLOCKED'.
        ls_claim-message = 'Productive IRN claiming is disabled.'.
      ELSE.
        TRY.
            SELECT DISTINCT billingdocumenttype
              FROM zi_billing_inv_rcm
              WHERE companycode     = @ls_key-companycode
                AND billingdocument = @ls_key-billingdocument
                AND fiscalyear      = @ls_key-fiscalyear
              INTO TABLE @DATA(lt_document_types).

            IF lines( lt_document_types ) <> 1.
              ls_claim-outcome = 'INVALID_KEY'.
              ls_claim-message = 'Eligible RCM document could not be uniquely identified.'.
            ELSE.
              lv_type = lt_document_types[ 1 ]-billingdocumenttype.
              ls_claim = zbp_i_billing_inv_rcm=>claim_invoice(
                im_bukrs = ls_key-companycode
                im_docno = ls_key-billingdocument
                im_year  = ls_key-fiscalyear
                im_type  = lv_type
              ).
            ENDIF.

          CATCH cx_root.
            CLEAR ls_claim.
            ls_claim-outcome = 'TECHNICAL_ERROR'.
            ls_claim-message = 'The processing claim could not be staged.'.
        ENDTRY.
      ENDIF.

      IF ls_claim-claim_staged <> abap_true.
        APPEND VALUE #(
          %tky = ls_key-%tky
          %cid = ls_key-%cid_ref
          %fail-cause = if_abap_behv=>cause-unspecific
          %op-%action-claimirn = if_abap_behv=>mk-on
        ) TO failed-rcminvoice.
        APPEND VALUE #(
          %tky = ls_key-%tky
          %cid = ls_key-%cid_ref
          %op-%action-claimirn = if_abap_behv=>mk-on
          %msg = new_message_with_text(
            severity = if_abap_behv_message=>severity-error
            text     = ls_claim-message
          )
        ) TO reported-rcminvoice.
        CONTINUE.
      ENDIF.

      "Return the staged state. A successful RAP save and readback confirm it.
      APPEND VALUE #(
        %tky = ls_key-%tky
        %cid_ref = ls_key-%cid_ref
        %param = VALUE #(
          companycode         = ls_key-companycode
          billingdocument     = ls_key-billingdocument
          fiscalyear          = ls_key-fiscalyear
          billingdocumenttype = lv_type
          rcmrequestmode      = 'P'
          rcmrequeststatus    = 'PROCESSING'
          rcmattemptcount     = 1
        )
      ) TO result.

      APPEND VALUE #(
        %tky = ls_key-%tky
        %cid = ls_key-%cid_ref
        %op-%action-claimirn = if_abap_behv=>mk-on
        %msg = new_message_with_text(
          severity = if_abap_behv_message=>severity-success
          text     = ls_claim-message
        )
      ) TO reported-rcminvoice.

    ENDLOOP.

  ENDMETHOD.

  METHOD dispatchirn.

    LOOP AT keys INTO DATA(ls_key).
      DATA ls_result TYPE zcl_einv_rcm_result_tx=>ty_dispatch_result.
      DATA lv_type TYPE zei_invrefnum-doc_type.
      CLEAR: ls_result, lv_type.

      IF lines( keys ) <> 1.
        ls_result-message = 'Submit one RCM invoice per RAP request.'.
      ELSE.
        submit_irn_for_document(
          EXPORTING
            im_bukrs = ls_key-companycode
            im_docno = ls_key-billingdocument
            im_year = ls_key-fiscalyear
            iv_recovery = abap_false
          IMPORTING
            ev_type = lv_type
            es_result = ls_result
        ).
      ENDIF.

      IF ls_result-result_staged <> abap_true
         AND ls_result-already_saved <> abap_true.
        APPEND VALUE #(
          %tky = ls_key-%tky
          %cid = ls_key-%cid_ref
          %fail-cause = if_abap_behv=>cause-unspecific
          %op-%action-dispatchirn = if_abap_behv=>mk-on
        ) TO failed-rcminvoice.
        APPEND VALUE #(
          %tky = ls_key-%tky
          %cid = ls_key-%cid_ref
          %op-%action-dispatchirn = if_abap_behv=>mk-on
          %msg = new_message_with_text(
            severity = if_abap_behv_message=>severity-error
            text = ls_result-message
          )
        ) TO reported-rcminvoice.
        CONTINUE.
      ENDIF.

      APPEND VALUE #(
        %tky = ls_key-%tky
        %cid_ref = ls_key-%cid_ref
        %param = VALUE #(
          companycode = ls_key-companycode
          billingdocument = ls_key-billingdocument
          fiscalyear = ls_key-fiscalyear
          billingdocumenttype = lv_type
          rcmrequestmode = 'P'
          rcmrequeststatus = ls_result-request_status
          rcmattemptcount = 1
        )
      ) TO result.

      APPEND VALUE #(
        %tky = ls_key-%tky
        %cid = ls_key-%cid_ref
        %op-%action-dispatchirn = if_abap_behv=>mk-on
        %msg = new_message_with_text(
          severity = COND #(
            WHEN ls_result-request_status = 'SUCCESS'
            THEN if_abap_behv_message=>severity-success
            ELSE if_abap_behv_message=>severity-warning
          )
          text = ls_result-message
        )
      ) TO reported-rcminvoice.
    ENDLOOP.

  ENDMETHOD.


  METHOD recoverirn.

    LOOP AT keys INTO DATA(ls_key).
      DATA ls_result TYPE zcl_einv_rcm_result_tx=>ty_dispatch_result.
      DATA lv_type TYPE zei_invrefnum-doc_type.
      CLEAR: ls_result, lv_type.

      IF lines( keys ) <> 1.
        ls_result-message = 'Submit one RCM invoice per RAP request.'.
      ELSE.
        submit_irn_for_document(
          EXPORTING
            im_bukrs = ls_key-companycode
            im_docno = ls_key-billingdocument
            im_year = ls_key-fiscalyear
            iv_recovery = abap_true
          IMPORTING
            ev_type = lv_type
            es_result = ls_result
        ).
      ENDIF.

      IF ls_result-result_staged <> abap_true
         AND ls_result-already_saved <> abap_true.
        APPEND VALUE #(
          %tky = ls_key-%tky
          %cid = ls_key-%cid_ref
          %fail-cause = if_abap_behv=>cause-unspecific
          %op-%action-recoverirn = if_abap_behv=>mk-on
        ) TO failed-rcminvoice.
        APPEND VALUE #(
          %tky = ls_key-%tky
          %cid = ls_key-%cid_ref
          %op-%action-recoverirn = if_abap_behv=>mk-on
          %msg = new_message_with_text(
            severity = if_abap_behv_message=>severity-error
            text = ls_result-message
          )
        ) TO reported-rcminvoice.
        CONTINUE.
      ENDIF.

      APPEND VALUE #(
        %tky = ls_key-%tky
        %cid_ref = ls_key-%cid_ref
        %param = VALUE #(
          companycode = ls_key-companycode
          billingdocument = ls_key-billingdocument
          fiscalyear = ls_key-fiscalyear
          billingdocumenttype = lv_type
          rcmrequestmode = 'P'
          rcmrequeststatus = ls_result-request_status
          rcmattemptcount = 1
        )
      ) TO result.

      APPEND VALUE #(
        %tky = ls_key-%tky
        %cid = ls_key-%cid_ref
        %op-%action-recoverirn = if_abap_behv=>mk-on
        %msg = new_message_with_text(
          severity = COND #(
            WHEN ls_result-request_status = 'SUCCESS'
            THEN if_abap_behv_message=>severity-success
            ELSE if_abap_behv_message=>severity-warning
          )
          text = ls_result-message
        )
      ) TO reported-rcminvoice.
    ENDLOOP.

  ENDMETHOD.


  METHOD submit_irn_for_document.

    CLEAR: ev_type, es_result.

    IF im_bukrs IS INITIAL OR im_docno IS INITIAL OR im_year IS INITIAL.
      es_result-message = 'Incomplete accounting document identity.'.
      RETURN.
    ENDIF.

    IF zcl_einv_rcm_request=>is_productive_enabled( ) <> abap_true
       OR zcl_einv_rcm=>is_live_irn_enabled( ) <> abap_true.
      es_result-message = 'Productive IRN submission is disabled.'.
      RETURN.
    ENDIF.

    TRY.
        SELECT DISTINCT billingdocumenttype
          FROM zi_billing_inv_rcm
          WHERE companycode = @im_bukrs
            AND billingdocument = @im_docno
            AND fiscalyear = @im_year
          INTO TABLE @DATA(lt_types).

        IF lines( lt_types ) <> 1.
          es_result-message = 'The RCM invoice could not be uniquely identified.'.
          RETURN.
        ENDIF.

        ev_type = lt_types[ 1 ]-billingdocumenttype.
        es_result = zbp_i_billing_inv_rcm=>submit_invoice(
          im_bukrs = im_bukrs
          im_docno = im_docno
          im_year = im_year
          im_type = ev_type
          iv_recovery = iv_recovery
        ).
      CATCH cx_root.
        es_result-message = 'The submission could not be confirmed.'.
    ENDTRY.

  ENDMETHOD.

  METHOD cirn.

    LOOP AT keys INTO DATA(ls_key).
      DATA ls_result TYPE zcl_einv_rcm_cancel_tx=>ty_rap_result.
      DATA lv_type TYPE zei_invrefnum-doc_type.
      CLEAR: ls_result, lv_type.

      IF lines( keys ) <> 1.
        ls_result-message = 'Process one cancellation per RAP request.'.
      ELSE.
        cancel_for_document(
          EXPORTING
            im_bukrs = ls_key-companycode
            im_docno = ls_key-billingdocument
            im_year = ls_key-fiscalyear
            iv_purpose = 'N'
            iv_reason = CONV string( ls_key-%param-cancelreason )
            iv_remarks = CONV string( ls_key-%param-cancelremarks )
          IMPORTING
            ev_type = lv_type
            es_result = ls_result
        ).
      ENDIF.

      IF ls_result-staged <> abap_true AND ls_result-already_saved <> abap_true.
        APPEND VALUE #(
          %tky = ls_key-%tky
          %cid = ls_key-%cid_ref
          %fail-cause = if_abap_behv=>cause-unspecific
          %op-%action-cirn = if_abap_behv=>mk-on
        ) TO failed-rcminvoice.
        APPEND VALUE #(
          %tky = ls_key-%tky
          %cid = ls_key-%cid_ref
          %op-%action-cirn = if_abap_behv=>mk-on
          %msg = new_message_with_text(
            severity = if_abap_behv_message=>severity-error
            text = ls_result-message
          )
        ) TO reported-rcminvoice.
        CONTINUE.
      ENDIF.

      APPEND VALUE #(
        %tky = ls_key-%tky
        %cid = ls_key-%cid_ref
        %op-%action-cirn = if_abap_behv=>mk-on
        %msg = new_message_with_text(
          severity = COND #(
            WHEN ls_result-request_status = 'UNKNOWN'
                 OR ls_result-request_status = 'PREP_ERROR'
            THEN if_abap_behv_message=>severity-warning
            ELSE if_abap_behv_message=>severity-success
          )
          text = ls_result-message
        )
      ) TO reported-rcminvoice.
    ENDLOOP.

  ENDMETHOD.


  METHOD dispatchcancelirn.

    LOOP AT keys INTO DATA(ls_key).
      DATA ls_result TYPE zcl_einv_rcm_cancel_tx=>ty_rap_result.
      DATA lv_type TYPE zei_invrefnum-doc_type.
      CLEAR: ls_result, lv_type.

      IF lines( keys ) <> 1.
        ls_result-message = 'Process one cancellation per RAP request.'.
      ELSE.
        cancel_for_document(
          EXPORTING
            im_bukrs = ls_key-companycode
            im_docno = ls_key-billingdocument
            im_year = ls_key-fiscalyear
            iv_purpose = 'X'
          IMPORTING
            ev_type = lv_type
            es_result = ls_result
        ).
      ENDIF.

      IF ls_result-staged <> abap_true AND ls_result-already_saved <> abap_true.
        APPEND VALUE #(
          %tky = ls_key-%tky
          %cid = ls_key-%cid_ref
          %fail-cause = if_abap_behv=>cause-unspecific
          %op-%action-dispatchcancelirn = if_abap_behv=>mk-on
        ) TO failed-rcminvoice.
        APPEND VALUE #(
          %tky = ls_key-%tky
          %cid = ls_key-%cid_ref
          %op-%action-dispatchcancelirn = if_abap_behv=>mk-on
          %msg = new_message_with_text(
            severity = if_abap_behv_message=>severity-error
            text = ls_result-message
          )
        ) TO reported-rcminvoice.
        CONTINUE.
      ENDIF.

      APPEND VALUE #(
        %tky = ls_key-%tky
        %cid_ref = ls_key-%cid_ref
        %param = VALUE #(
          companycode = ls_key-companycode
          billingdocument = ls_key-billingdocument
          fiscalyear = ls_key-fiscalyear
          billingdocumenttype = lv_type
          rcmcancelstatus = ls_result-request_status
          rcmcancelattempts = 1
        )
      ) TO result.

      APPEND VALUE #(
        %tky = ls_key-%tky
        %cid = ls_key-%cid_ref
        %op-%action-dispatchcancelirn = if_abap_behv=>mk-on
        %msg = new_message_with_text(
          severity = COND #(
            WHEN ls_result-request_status = 'UNKNOWN'
                 OR ls_result-request_status = 'PREP_ERROR'
            THEN if_abap_behv_message=>severity-warning
            ELSE if_abap_behv_message=>severity-success
          )
          text = ls_result-message
        )
      ) TO reported-rcminvoice.
    ENDLOOP.

  ENDMETHOD.


  METHOD recovercancelirn.

    LOOP AT keys INTO DATA(ls_key).
      DATA ls_result TYPE zcl_einv_rcm_cancel_tx=>ty_rap_result.
      DATA lv_type TYPE zei_invrefnum-doc_type.
      CLEAR: ls_result, lv_type.

      IF lines( keys ) <> 1.
        ls_result-message = 'Process one cancellation per RAP request.'.
      ELSE.
        cancel_for_document(
          EXPORTING
            im_bukrs = ls_key-companycode
            im_docno = ls_key-billingdocument
            im_year = ls_key-fiscalyear
            iv_purpose = 'Y'
          IMPORTING
            ev_type = lv_type
            es_result = ls_result
        ).
      ENDIF.

      IF ls_result-staged <> abap_true AND ls_result-already_saved <> abap_true.
        APPEND VALUE #(
          %tky = ls_key-%tky
          %cid = ls_key-%cid_ref
          %fail-cause = if_abap_behv=>cause-unspecific
          %op-%action-recovercancelirn = if_abap_behv=>mk-on
        ) TO failed-rcminvoice.
        APPEND VALUE #(
          %tky = ls_key-%tky
          %cid = ls_key-%cid_ref
          %op-%action-recovercancelirn = if_abap_behv=>mk-on
          %msg = new_message_with_text(
            severity = if_abap_behv_message=>severity-error
            text = ls_result-message
          )
        ) TO reported-rcminvoice.
        CONTINUE.
      ENDIF.

      APPEND VALUE #(
        %tky = ls_key-%tky
        %cid_ref = ls_key-%cid_ref
        %param = VALUE #(
          companycode = ls_key-companycode
          billingdocument = ls_key-billingdocument
          fiscalyear = ls_key-fiscalyear
          billingdocumenttype = lv_type
          rcmcancelstatus = ls_result-request_status
          rcmcancelattempts = 1
        )
      ) TO result.

      APPEND VALUE #(
        %tky = ls_key-%tky
        %cid = ls_key-%cid_ref
        %op-%action-recovercancelirn = if_abap_behv=>mk-on
        %msg = new_message_with_text(
          severity = COND #(
            WHEN ls_result-request_status = 'UNKNOWN'
                 OR ls_result-request_status = 'PREP_ERROR'
            THEN if_abap_behv_message=>severity-warning
            ELSE if_abap_behv_message=>severity-success
          )
          text = ls_result-message
        )
      ) TO reported-rcminvoice.
    ENDLOOP.

  ENDMETHOD.


  METHOD cancel_for_document.

    CLEAR: ev_type, es_result.
    IF im_bukrs IS INITIAL OR im_docno IS INITIAL OR im_year IS INITIAL.
      es_result-message = 'Incomplete cancellation document identity.'.
      RETURN.
    ENDIF.

    IF zcl_einv_rcm_cancel=>is_live_cancel_enabled( ) <> abap_true
       OR zcl_einv_rcm=>is_live_irn_enabled( ) <> abap_true
       OR zcl_einv_rcm_request=>is_productive_enabled( ) <> abap_true.
      es_result-message = 'Live IRN cancellation is disabled.'.
      RETURN.
    ENDIF.

    TRY.
        SELECT DISTINCT
       billingdocumenttype,
       einvoicedocumenttype
  FROM zi_billing_inv_rcm
  WHERE companycode     = @im_bukrs
    AND billingdocument = @im_docno
    AND fiscalyear      = @im_year
  INTO TABLE @DATA(lt_document_types).

        IF lines( lt_document_types ) <> 1.
          es_result-message =
            'The RCM invoice could not be uniquely identified.'.
          RETURN.
        ENDIF.

        ev_type = lt_document_types[ 1 ]-billingdocumenttype.

        IF lt_document_types[ 1 ]-einvoicedocumenttype <> 'INV'
            AND lt_document_types[ 1 ]-einvoicedocumenttype <> 'CRN'.
          es_result-message =
            'Cancellation requires an RCM INV or CRN document.'.
          RETURN.
        ENDIF.

        IF ev_type <> 'RE'
           AND ev_type <> 'VI'
           AND ev_type <> 'RR'
           AND ev_type <> 'VN'.
          es_result-message =
            'Unsupported RCM cancellation document type.'.
          RETURN.
        ENDIF.

        ev_type = lt_document_types[ 1 ]-billingdocumenttype.
        es_result = zbp_i_billing_inv_rcm=>cancel_invoice(
          is_key = VALUE #(
            bukrs = im_bukrs
            docno = im_docno
            doc_year = im_year
            doc_type = ev_type
          )
          iv_purpose = iv_purpose
          iv_reason = iv_reason
          iv_remarks = iv_remarks
        ).

      CATCH cx_root.
        es_result-message = 'The cancellation action requires reconciliation.'.
    ENDTRY.

  ENDMETHOD.
  METHOD stagesimulation.
    DATA:
      lv_message TYPE string.
    DATA(lo_request) =
      NEW zcl_einv_rcm_request( ).
    LOOP AT keys INTO DATA(ls_key).
      CLEAR lv_message.
      TRY.
          "==============================================
          " Stage processing request and JSON payload
          "==============================================
          DATA(ls_result) =
            lo_request->stage_simulation(
              im_bukrs = ls_key-companycode
              im_docno = ls_key-billingdocument
              im_year  = ls_key-fiscalyear
            ).
          CASE ls_result-status.
            WHEN zcl_einv_rcm_request=>gc_success.
              APPEND VALUE #(
                %tky = ls_key-%tky
                %msg = new_message_with_text(
                  severity =
                    if_abap_behv_message=>severity-success
                  text =
                    'Simulation staged. No API call.'
                )
              ) TO reported-rcminvoice.
              CONTINUE.
            WHEN zcl_einv_rcm_request=>gc_duplicate.
              APPEND VALUE #(
                %tky = ls_key-%tky
                %msg = new_message_with_text(
                  severity =
                    if_abap_behv_message=>severity-success
                  text =
                    'Simulation request already exists.'
                )
              ) TO reported-rcminvoice.
              CONTINUE.
            WHEN OTHERS.
              lv_message = ls_result-message.
          ENDCASE.
        CATCH cx_root INTO DATA(lx_error).
          lv_message = lx_error->get_text( ).
      ENDTRY.
      IF lv_message IS INITIAL.
        lv_message = 'Simulation staging failed.'.
      ENDIF.
      "==================================================
      " Report failed action
      "==================================================
      APPEND VALUE #(
        %tky = ls_key-%tky
        %cid = ls_key-%cid_ref
        %fail-cause =
          if_abap_behv=>cause-unspecific
        %action-stagesimulation =
          if_abap_behv=>mk-on
      ) TO failed-rcminvoice.
      APPEND VALUE #(
        %tky = ls_key-%tky
        %msg = new_message_with_text(
          severity =
            if_abap_behv_message=>severity-error
          text = lv_message
        )
      ) TO reported-rcminvoice.
    ENDLOOP.
    "No COMMIT
    "No ROLLBACK
    "No HTTP execution
  ENDMETHOD.
ENDCLASS.


CLASS lsc_rcm_cancel DEFINITION
  INHERITING FROM cl_abap_behavior_saver_failed.

  PROTECTED SECTION.
    METHODS check_before_save REDEFINITION.
    METHODS save REDEFINITION.
    METHODS cleanup REDEFINITION.
    METHODS cleanup_finalize REDEFINITION.
ENDCLASS.


CLASS lsc_rcm_cancel IMPLEMENTATION.

  METHOD check_before_save.

    DATA(ls_key) = zbp_i_billing_inv_rcm=>gs_cancel_save_key.
    IF ls_key IS INITIAL.
      RETURN.
    ENDIF.

    DATA(lv_error) = zcl_einv_rcm_cancel_tx=>check_rap_save( ls_key ).
    IF lv_error IS NOT INITIAL.
      APPEND VALUE #(
        companycode = ls_key-bukrs
        billingdocument = ls_key-docno
        fiscalyear = ls_key-doc_year
        %fail-cause = if_abap_behv=>cause-unspecific
      ) TO failed-rcminvoice.
      APPEND VALUE #(
        companycode = ls_key-bukrs
        billingdocument = ls_key-docno
        fiscalyear = ls_key-doc_year
        %msg = new_message_with_text(
          severity = if_abap_behv_message=>severity-error
          text = lv_error
        )
      ) TO reported-rcminvoice.
    ENDIF.

  ENDMETHOD.


  METHOD save.

    DATA(ls_key) = zbp_i_billing_inv_rcm=>gs_cancel_save_key.
    IF ls_key IS INITIAL.
      RETURN.
    ENDIF.

    DATA(lv_error) = zbp_i_billing_inv_rcm=>save_cancel_invoice( ).
    IF lv_error IS NOT INITIAL.
      APPEND VALUE #(
        companycode = ls_key-bukrs
        billingdocument = ls_key-docno
        fiscalyear = ls_key-doc_year
        %fail-cause = if_abap_behv=>cause-unspecific
      ) TO failed-rcminvoice.
      APPEND VALUE #(
        companycode = ls_key-bukrs
        billingdocument = ls_key-docno
        fiscalyear = ls_key-doc_year
        %msg = new_message_with_text(
          severity = if_abap_behv_message=>severity-error
          text = lv_error
        )
      ) TO reported-rcminvoice.
    ENDIF.

  ENDMETHOD.


  METHOD cleanup.
    zbp_i_billing_inv_rcm=>clear_cancel_invoice( ).
  ENDMETHOD.


  METHOD cleanup_finalize.
    zbp_i_billing_inv_rcm=>clear_cancel_invoice( ).
  ENDMETHOD.

ENDCLASS.

