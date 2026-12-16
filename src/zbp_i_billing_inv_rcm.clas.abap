CLASS zbp_i_billing_inv_rcm DEFINITION PUBLIC ABSTRACT FINAL FOR BEHAVIOR OF zi_billing_inv_rcm.
  PUBLIC SECTION.
    CLASS-METHODS consume_claim_scope
      IMPORTING
        im_bukrs          TYPE bukrs
        im_docno          TYPE zei_j_1ig_docno
        im_year           TYPE gjahr
        im_type           TYPE zei_invrefnum-doc_type
        iv_purpose        TYPE c DEFAULT 'C'
      RETURNING
        VALUE(rv_allowed) TYPE abap_bool.

  PRIVATE SECTION.
    TYPES:
      BEGIN OF ty_claim_scope,
        client             TYPE zteinv_rcm_req-client,
        companycode        TYPE bukrs,
        accountingdocument TYPE zei_j_1ig_docno,
        fiscalyear         TYPE gjahr,
        documenttype       TYPE zei_invrefnum-doc_type,
        intended_user      TYPE zteinv_rcm_req-created_by,
        purpose            TYPE c LENGTH 1,
      END OF ty_claim_scope.

    CLASS-DATA gs_claim_scope TYPE ty_claim_scope.

    CLASS-DATA gs_cancel_save_key TYPE zcl_einv_rcm_cancel_tx=>ty_rap_key.

    CLASS-METHODS cancel_invoice
      IMPORTING
                is_key           TYPE zcl_einv_rcm_cancel_tx=>ty_rap_key
                iv_purpose       TYPE c
                iv_reason        TYPE string OPTIONAL
                iv_remarks       TYPE string OPTIONAL
      RETURNING VALUE(rs_result) TYPE zcl_einv_rcm_cancel_tx=>ty_rap_result.

    CLASS-METHODS save_cancel_invoice
      RETURNING VALUE(rv_error) TYPE string.

    CLASS-METHODS clear_cancel_invoice.

    CLASS-METHODS submit_invoice
      IMPORTING
                im_bukrs         TYPE bukrs
                im_docno         TYPE zei_j_1ig_docno
                im_year          TYPE gjahr
                im_type          TYPE zei_invrefnum-doc_type
                iv_recovery      TYPE abap_bool
      RETURNING VALUE(rs_result) TYPE zcl_einv_rcm_result_tx=>ty_dispatch_result.

    CLASS-METHODS claim_invoice
      IMPORTING
        im_bukrs         TYPE bukrs
        im_docno         TYPE zei_j_1ig_docno
        im_year          TYPE gjahr
        im_type          TYPE zei_invrefnum-doc_type
      RETURNING
        VALUE(rs_result) TYPE zcl_einv_rcm_result_tx=>ty_claim_result.
ENDCLASS.



CLASS zbp_i_billing_inv_rcm IMPLEMENTATION.


  METHOD consume_claim_scope.

    DATA(ls_scope) = gs_claim_scope.
    CLEAR gs_claim_scope.

    rv_allowed = xsdbool(
      ls_scope-intended_user IS NOT INITIAL
      AND ls_scope-client = sy-mandt
      AND ls_scope-companycode = im_bukrs
      AND ls_scope-accountingdocument = im_docno
      AND ls_scope-fiscalyear = im_year
      AND ls_scope-documenttype = im_type
      AND ls_scope-purpose = iv_purpose
      AND ls_scope-intended_user =
            cl_abap_context_info=>get_user_technical_name( )
    ).

  ENDMETHOD.


  METHOD cancel_invoice.

    IF gs_claim_scope IS NOT INITIAL OR gs_cancel_save_key IS NOT INITIAL.
      rs_result-message = 'Another cancellation operation is active in this transaction.'.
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
        'Invalid cancellation document identity.'.
      RETURN.

    ENDIF.

    TRY.
        DATA(lv_user) = cl_abap_context_info=>get_user_technical_name( ).
        IF lv_user IS INITIAL.
          rs_result-message = 'Cancellation user could not be verified.'.
          RETURN.
        ENDIF.

        gs_claim_scope = VALUE #(
          client = sy-mandt
          companycode = is_key-bukrs
          accountingdocument = is_key-docno
          fiscalyear = is_key-doc_year
          documenttype = is_key-doc_type
          intended_user = lv_user
          purpose = iv_purpose
        ).
        rs_result = zcl_einv_rcm_cancel_tx=>from_invoice(
          is_key = is_key
          iv_purpose = iv_purpose
          iv_reason = iv_reason
          iv_remarks = iv_remarks
        ).
        IF rs_result-staged = abap_true.
          gs_cancel_save_key = is_key.
        ENDIF.

      CATCH cx_root.
        clear_cancel_invoice( ).
        CLEAR rs_result.
        rs_result-message = 'The cancellation operation could not be confirmed.'.
    ENDTRY.

    CLEAR gs_claim_scope.

  ENDMETHOD.


  METHOD save_cancel_invoice.

    IF gs_cancel_save_key IS INITIAL.
      RETURN.
    ENDIF.

    IF gs_claim_scope IS NOT INITIAL.
      rv_error = 'An unexpected cancellation scope is still active.'.
      RETURN.
    ENDIF.

    TRY.
        gs_claim_scope = VALUE #(
          client = sy-mandt
          companycode = gs_cancel_save_key-bukrs
          accountingdocument = gs_cancel_save_key-docno
          fiscalyear = gs_cancel_save_key-doc_year
          documenttype = gs_cancel_save_key-doc_type
          intended_user = cl_abap_context_info=>get_user_technical_name( )
          purpose = 'V'
        ).
        rv_error = zcl_einv_rcm_cancel_tx=>save_from_invoice( gs_cancel_save_key ).
      CATCH cx_root.
        rv_error = 'Cancellation persistence could not be confirmed.'.
    ENDTRY.

    CLEAR gs_claim_scope.

  ENDMETHOD.


  METHOD clear_cancel_invoice.

    CLEAR: gs_claim_scope, gs_cancel_save_key.
    zcl_einv_rcm_cancel_tx=>clear_rap_context( ).

  ENDMETHOD.


  METHOD submit_invoice.

    IF im_bukrs IS INITIAL OR im_docno IS INITIAL OR im_year IS INITIAL
              OR ( im_type <> 'RE'
            AND im_type <> 'VI'
            AND im_type <> 'RR'
            AND im_type <> 'VN' ).
      rs_result-message = 'Invalid productive document identity.'.
      RETURN.
    ENDIF.

    IF zcl_einv_rcm_request=>is_productive_enabled( ) <> abap_true
       OR zcl_einv_rcm=>is_live_irn_enabled( ) <> abap_true
       OR gs_claim_scope IS NOT INITIAL.
      rs_result-message = 'Productive IRN submission is unavailable.'.
      RETURN.
    ENDIF.

    TRY.
        DATA(lv_user) = cl_abap_context_info=>get_user_technical_name( ).
        IF lv_user IS INITIAL.
          rs_result-message = 'The current processing user could not be verified.'.
          RETURN.
        ENDIF.

        gs_claim_scope = VALUE #(
          client = sy-mandt
          companycode = im_bukrs
          accountingdocument = im_docno
          fiscalyear = im_year
          documenttype = im_type
          intended_user = lv_user
          purpose = COND #( WHEN iv_recovery = abap_true THEN 'R' ELSE 'D' )
        ).

        rs_result = zcl_einv_rcm_result_tx=>dispatch_from_invoice(
          im_bukrs = im_bukrs
          im_docno = im_docno
          im_year = im_year
          im_type = im_type
          iv_recovery = iv_recovery
        ).
      CATCH cx_root.
        CLEAR rs_result.
        rs_result-message = 'The provider submission could not be confirmed.'.
    ENDTRY.

    CLEAR gs_claim_scope.

  ENDMETHOD.


  METHOD claim_invoice.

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

    IF zcl_einv_rcm_request=>is_productive_enabled( ) <> abap_true
       OR zcl_einv_rcm=>is_live_irn_enabled( ) <> abap_true.
      rs_result-outcome = 'BLOCKED'.
      rs_result-message = 'Productive IRN claiming is disabled.'.
      RETURN.
    ENDIF.

    IF gs_claim_scope IS NOT INITIAL.
      rs_result-outcome = 'CONTEXT_ACTIVE'.
      rs_result-message = 'An invoice claim call is already active.'.
      RETURN.
    ENDIF.

    TRY.
        DATA(lv_user) = cl_abap_context_info=>get_user_technical_name( ).
        IF lv_user IS INITIAL.
          rs_result-outcome = 'WRONG_OWNER'.
          rs_result-message = 'The current user cannot claim this request.'.
          RETURN.
        ENDIF.

        gs_claim_scope = VALUE #(
          client             = sy-mandt
          companycode        = im_bukrs
          accountingdocument = im_docno
          fiscalyear         = im_year
          documenttype       = im_type
          intended_user      = lv_user
          purpose            = 'C'
        ).

        rs_result = zcl_einv_rcm_result_tx=>claim_from_invoice(
          im_bukrs = im_bukrs
          im_docno = im_docno
          im_year  = im_year
          im_type  = im_type
        ).

      CATCH cx_root.
        CLEAR rs_result.
        rs_result-outcome = 'TECHNICAL_ERROR'.
        rs_result-message = 'The invoice claim call failed.'.
    ENDTRY.

    CLEAR gs_claim_scope.

  ENDMETHOD.
ENDCLASS.
