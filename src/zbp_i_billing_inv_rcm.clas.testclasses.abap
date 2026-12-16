CLASS ltc_rcm_claim_scope DEFINITION
  FINAL
  FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.

  PRIVATE SECTION.
    CONSTANTS:
      gc_company  TYPE bukrs VALUE 'TST0',
      gc_document TYPE zei_j_1ig_docno VALUE '9999999999',
      gc_year     TYPE gjahr VALUE '2099'.

    DATA mo_sql TYPE REF TO if_osql_test_environment.

    METHODS teardown.
    METHODS test_scope_once_for_re_and_vi FOR TESTING.
    METHODS test_wrong_document FOR TESTING.
    METHODS test_wrong_user FOR TESTING.
    METHODS test_untrusted_worker_call FOR TESTING.
    METHODS test_purpose_is_single_use FOR TESTING.
    METHODS test_unsupported_type FOR TESTING.
    METHODS test_claim_action_disabled FOR TESTING.
    METHODS test_submission_disabled FOR TESTING.

    METHODS seed_scope
      IMPORTING
        iv_type TYPE zei_invrefnum-doc_type
        iv_user TYPE zteinv_rcm_req-created_by.
ENDCLASS.


CLASS ltc_rcm_claim_scope IMPLEMENTATION.

  METHOD teardown.
    CLEAR zbp_i_billing_inv_rcm=>gs_claim_scope.
    IF mo_sql IS BOUND.
      mo_sql->destroy( ).
    ENDIF.
  ENDMETHOD.


  METHOD seed_scope.
    zbp_i_billing_inv_rcm=>gs_claim_scope = VALUE #(
      client             = sy-mandt
      companycode        = gc_company
      accountingdocument = gc_document
      fiscalyear         = gc_year
      documenttype       = iv_type
      intended_user      = iv_user
      purpose            = 'C'
    ).
  ENDMETHOD.


  METHOD test_scope_once_for_re_and_vi.
    TYPES ty_document_types TYPE STANDARD TABLE OF zei_invrefnum-doc_type
      WITH EMPTY KEY.

    DATA(lt_types) = VALUE ty_document_types( ( 'RE' ) ( 'VI' ) ).
    DATA lv_user TYPE zteinv_rcm_req-created_by.

    lv_user = cl_abap_context_info=>get_user_technical_name( ).

    LOOP AT lt_types INTO DATA(lv_type).
      seed_scope( iv_type = lv_type iv_user = lv_user ).

      cl_abap_unit_assert=>assert_equals(
        exp = abap_true
        act = zbp_i_billing_inv_rcm=>consume_claim_scope(
                im_bukrs = gc_company
                im_docno = gc_document
                im_year  = gc_year
                im_type  = lv_type
              )
      ).
      cl_abap_unit_assert=>assert_equals(
        exp = abap_false
        act = zbp_i_billing_inv_rcm=>consume_claim_scope(
                im_bukrs = gc_company
                im_docno = gc_document
                im_year  = gc_year
                im_type  = lv_type
              )
      ).
    ENDLOOP.
  ENDMETHOD.


  METHOD test_wrong_document.
    DATA lv_user TYPE zteinv_rcm_req-created_by.

    lv_user = cl_abap_context_info=>get_user_technical_name( ).

    seed_scope(
      iv_type = 'VI'
      iv_user = lv_user
    ).

    cl_abap_unit_assert=>assert_equals(
      exp = abap_false
      act = zbp_i_billing_inv_rcm=>consume_claim_scope(
              im_bukrs = gc_company
              im_docno = '9999999998'
              im_year  = gc_year
              im_type  = 'VI'
            )
    ).
    cl_abap_unit_assert=>assert_initial(
      act = zbp_i_billing_inv_rcm=>gs_claim_scope
    ).
  ENDMETHOD.


  METHOD test_wrong_user.
    DATA lv_other_user TYPE zteinv_rcm_req-created_by.

    lv_other_user = COND #(
      WHEN cl_abap_context_info=>get_user_technical_name( ) = 'CLAIM_OTHER1'
      THEN 'CLAIM_OTHER2'
      ELSE 'CLAIM_OTHER1'
    ).

    seed_scope( iv_type = 'RE' iv_user = lv_other_user ).

    cl_abap_unit_assert=>assert_equals(
      exp = abap_false
      act = zbp_i_billing_inv_rcm=>consume_claim_scope(
              im_bukrs = gc_company
              im_docno = gc_document
              im_year  = gc_year
              im_type  = 'RE'
            )
    ).
    cl_abap_unit_assert=>assert_initial(
      act = zbp_i_billing_inv_rcm=>gs_claim_scope
    ).
  ENDMETHOD.


  METHOD test_purpose_is_single_use.

    DATA lv_user TYPE zteinv_rcm_req-created_by.

    lv_user = cl_abap_context_info=>get_user_technical_name( ).

    seed_scope(
      iv_type = 'VI'
      iv_user = lv_user
    ).

    DATA(ls_result) = zcl_einv_rcm_result_tx=>dispatch_from_invoice(
      im_bukrs = gc_company
      im_docno = gc_document
      im_year = gc_year
      im_type = 'VI'
      iv_recovery = abap_false
    ).

    cl_abap_unit_assert=>assert_initial( act = ls_result-result_staged ).
    cl_abap_unit_assert=>assert_initial( act = ls_result-already_saved ).
    cl_abap_unit_assert=>assert_equals(
      exp = 'The invoice submission has no valid caller scope.'
      act = ls_result-message
    ).
    cl_abap_unit_assert=>assert_initial(
      act = zbp_i_billing_inv_rcm=>gs_claim_scope
    ).

  ENDMETHOD.

  METHOD test_untrusted_worker_call.
    DATA(ls_result) = zcl_einv_rcm_result_tx=>claim_from_invoice(
      im_bukrs = gc_company
      im_docno = gc_document
      im_year  = gc_year
      im_type  = 'VI'
    ).

    cl_abap_unit_assert=>assert_equals(
      exp = 'UNTRUSTED_CALL'
      act = ls_result-outcome
    ).
    cl_abap_unit_assert=>assert_initial( act = ls_result-claim_staged ).
  ENDMETHOD.


  METHOD test_unsupported_type.
    DATA(ls_result) = zbp_i_billing_inv_rcm=>claim_invoice(
      im_bukrs = gc_company
      im_docno = gc_document
      im_year  = gc_year
      im_type  = 'SA'
    ).

    cl_abap_unit_assert=>assert_equals(
      exp = 'INVALID_KEY'
      act = ls_result-outcome
    ).
    cl_abap_unit_assert=>assert_initial(
      act = zbp_i_billing_inv_rcm=>gs_claim_scope
    ).
  ENDMETHOD.


  METHOD test_submission_disabled.

    cl_abap_unit_assert=>assert_equals(
      exp = abap_false
      act = zcl_einv_rcm_request=>is_productive_enabled( )
    ).
    cl_abap_unit_assert=>assert_equals(
      exp = abap_false
      act = zcl_einv_rcm=>is_live_irn_enabled( )
    ).
    cl_abap_unit_assert=>assert_equals(
      exp = abap_false
      act = zcl_einv_rcm_cancel=>is_live_cancel_enabled( )
    ).

    DATA(ls_dispatch) = zbp_i_billing_inv_rcm=>submit_invoice(
      im_bukrs = gc_company
      im_docno = gc_document
      im_year = gc_year
      im_type = 'RE'
      iv_recovery = abap_false
    ).
    DATA(ls_recovery) = zbp_i_billing_inv_rcm=>submit_invoice(
      im_bukrs = gc_company
      im_docno = gc_document
      im_year = gc_year
      im_type = 'VI'
      iv_recovery = abap_true
    ).

    cl_abap_unit_assert=>assert_initial( act = ls_dispatch-result_staged ).
    cl_abap_unit_assert=>assert_initial( act = ls_recovery-result_staged ).
    cl_abap_unit_assert=>assert_equals(
      exp = 'Productive IRN submission is unavailable.'
      act = ls_dispatch-message
    ).
    cl_abap_unit_assert=>assert_equals(
      exp = 'Productive IRN submission is unavailable.'
      act = ls_recovery-message
    ).
    cl_abap_unit_assert=>assert_initial(
      act = zbp_i_billing_inv_rcm=>gs_claim_scope
    ).

  ENDMETHOD.


  METHOD test_claim_action_disabled.
    DATA lt_documents TYPE STANDARD TABLE OF zi_billing_inv_rcm WITH EMPTY KEY.

    cl_abap_unit_assert=>assert_equals(
      exp = abap_false
      act = zcl_einv_rcm_request=>is_productive_enabled( )
    ).
    cl_abap_unit_assert=>assert_equals(
      exp = abap_false
      act = zcl_einv_rcm=>is_live_irn_enabled( )
    ).
    cl_abap_unit_assert=>assert_equals(
      exp = abap_false
      act = zcl_einv_rcm_cancel=>is_live_cancel_enabled( )
    ).

    mo_sql = cl_osql_test_environment=>create(
      i_dependency_list = VALUE #( ( 'ZI_BILLING_INV_RCM' ) )
    ).

    lt_documents = VALUE #(
      (
        companycode = gc_company
        billingdocument = gc_document
        fiscalyear = gc_year
        billingdocumenttype = 'RE'
      )
      (
        companycode = gc_company
        billingdocument = '9999999998'
        fiscalyear = gc_year
        billingdocumenttype = 'VI'
      )
    ).
    mo_sql->insert_test_data( i_data = lt_documents i_client = sy-mandt ).

    LOOP AT lt_documents INTO DATA(ls_document).
      MODIFY ENTITIES OF zi_billing_inv_rcm
        ENTITY rcminvoice
        EXECUTE claimirn
        FROM VALUE #(
          (
            companycode     = ls_document-companycode
            billingdocument = ls_document-billingdocument
            fiscalyear      = ls_document-fiscalyear
          )
        )
        RESULT DATA(lt_result)
        FAILED DATA(ls_failed)
        REPORTED DATA(ls_reported).

      ROLLBACK ENTITIES.

      cl_abap_unit_assert=>assert_initial( act = lt_result ).
      cl_abap_unit_assert=>assert_equals(
        exp = 1
        act = lines( ls_failed-rcminvoice )
      ).

      DATA(lv_switch_message) = abap_false.
      LOOP AT ls_reported-rcminvoice INTO DATA(ls_report).
        IF ls_report-%msg IS BOUND
           AND ls_report-%msg->if_message~get_text( ) =
                 'Productive IRN claiming is disabled.'.
          lv_switch_message = abap_true.
          EXIT.
        ENDIF.
      ENDLOOP.

      cl_abap_unit_assert=>assert_equals(
        exp = abap_true
        act = lv_switch_message
      ).
      cl_abap_unit_assert=>assert_initial(
        act = zbp_i_billing_inv_rcm=>gs_claim_scope
      ).
    ENDLOOP.
  ENDMETHOD.

ENDCLASS.

