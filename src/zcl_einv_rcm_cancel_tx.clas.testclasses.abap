CLASS ltc_cancel_tx DEFINITION DEFERRED.

CLASS zcl_einv_rcm_cancel_tx DEFINITION
  LOCAL FRIENDS ltc_cancel_tx.

CLASS ltc_cancel_tx DEFINITION
  FINAL
  FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.

  PRIVATE SECTION.

    CLASS-DATA go_environment
      TYPE REF TO if_osql_test_environment.

    CONSTANTS:
      gc_bukrs TYPE bukrs VALUE 'TST0',
      gc_docno TYPE zei_j_1ig_docno VALUE '9999999999',
      gc_year  TYPE gjahr VALUE '2099',
      gc_type  TYPE zei_invrefnum-doc_type VALUE 'RE',
      gc_irn   TYPE string VALUE
        '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
      gc_cancel_date TYPE string VALUE '2026-12-04 15:00:00',
      gc_original_json TYPE string VALUE '{"unit_test":true}'.

    CLASS-METHODS:
      class_setup,
      class_teardown.

    METHODS:
      setup,
      teardown,
      test_guard                 FOR TESTING,
      test_claim_duplicate       FOR TESTING,
      test_inactive_irn          FOR TESTING,
      test_timeout               FOR TESTING,
      test_prep_error            FOR TESTING,
      test_candidate_unknown     FOR TESTING,
      test_rollback              FOR TESTING,
      test_confirmed_success     FOR TESTING,
      test_confirmed_fail_irn    FOR TESTING,
      test_confirmed_fail_claim  FOR TESTING,
      test_confirmed_guard       FOR TESTING,
      test_productive_disabled   FOR TESTING.

    METHODS test_stage_only_re_vi FOR TESTING.
    METHODS test_rap_writer_rollback FOR TESTING.
    METHODS test_rap_scope_required FOR TESTING.

    METHODS create_claim
      RETURNING VALUE(rs_result) TYPE zcl_einv_rcm_cancel_tx=>ty_result.

    METHODS assert_status
      IMPORTING im_status TYPE string.

    METHODS assert_irn_unchanged.

    METHODS run_confirmed_case
      IMPORTING im_fault TYPE c.

    METHODS build_confirmed_http
      RETURNING VALUE(rs_http) TYPE zcl_einv_rcm=>ty_http_result.

ENDCLASS.


CLASS ltc_cancel_tx IMPLEMENTATION.

  METHOD class_setup.

    go_environment = cl_osql_test_environment=>create(
      i_dependency_list = VALUE #(
        ( 'ZTEINV_RCM_CAN' )
        ( 'ZTEINV_RCM_REQ' )
        ( 'ZEI_INVREFNUM' )
        ( 'ZTSD_EI_LOG' )
        ( 'ZTSD_EINV_JSON' )
      )
    ).

  ENDMETHOD.


  METHOD class_teardown.

    CLEAR:
      zcl_einv_rcm_cancel_tx=>gv_test_active,
      zcl_einv_rcm_cancel_tx=>gv_confirmed_test_active,
      zcl_einv_rcm_cancel_tx=>gv_confirmed_fault_at.

    IF go_environment IS BOUND.
      go_environment->destroy( ).
      CLEAR go_environment.
    ENDIF.

  ENDMETHOD.


  METHOD setup.

    CLEAR:
      zcl_einv_rcm_cancel_tx=>gv_test_active,
      zcl_einv_rcm_cancel_tx=>gv_confirmed_test_active,
      zcl_einv_rcm_cancel_tx=>gv_confirmed_fault_at.

    cl_abap_unit_assert=>assert_bound( act = go_environment ).
    go_environment->clear_doubles( ).

    "All productive execution must be disabled.
    cl_abap_unit_assert=>assert_false(
      act = zcl_einv_rcm_request=>is_productive_enabled( ) ).
    cl_abap_unit_assert=>assert_false(
      act = zcl_einv_rcm=>is_live_irn_enabled( ) ).
    cl_abap_unit_assert=>assert_false(
      act = zcl_einv_rcm_cancel=>is_live_cancel_enabled( ) ).

    "Prepare original synthetic generation request.
    DATA lt_request TYPE STANDARD TABLE OF zteinv_rcm_req WITH EMPTY KEY.
    lt_request = VALUE #(
      ( client        = sy-mandt
        bukrs         = gc_bukrs
        docno         = gc_docno
        doc_year      = gc_year
        doc_type      = gc_type
        proc_mode     = 'P'
        req_status    = 'SUCCESS'
        attempt_count = 1
        bupla         = '1027'
        odn           = 'TST-RAP-0002'
        odn_date      = '20261204'
        gstin         = '27AAAAA0000A1Z5' )
    ).
    go_environment->insert_test_data( lt_request ).

    "Prepare synthetic active IRN.
    DATA lt_irn TYPE STANDARD TABLE OF zei_invrefnum WITH EMPTY KEY.
    lt_irn = VALUE #(
      ( bukrs      = gc_bukrs
        docno      = gc_docno
        doc_year   = gc_year
        doc_type   = gc_type
        version    = 1
        bupla      = '1027'
        odn        = 'TST-RAP-0002'
        odn_date   = '20261204'
        irn        = gc_irn
        ack_no     = '123456789012345'
        ack_date   = '2026-12-04 10:00:00'
        irn_status = 'ACT'
        ernam      = 'MOCK_TEST' )
    ).
    go_environment->insert_test_data( lt_irn ).

    "Verify isolated dependencies before enabling the test guard.
    SELECT COUNT( * ) FROM zteinv_rcm_can INTO @DATA(lv_cancel_count).
    SELECT COUNT( * ) FROM zteinv_rcm_req INTO @DATA(lv_request_count).
    SELECT COUNT( * ) FROM zei_invrefnum INTO @DATA(lv_irn_count).
    cl_abap_unit_assert=>assert_equals( act = lv_cancel_count exp = 0 ).
    cl_abap_unit_assert=>assert_equals( act = lv_request_count exp = 1 ).
    cl_abap_unit_assert=>assert_equals( act = lv_irn_count exp = 1 ).
    assert_irn_unchanged( ).

    zcl_einv_rcm_cancel_tx=>gv_test_active = abap_true.

  ENDMETHOD.


  METHOD teardown.
    zcl_einv_rcm_cancel_tx=>clear_rap_context( ).

    CLEAR:
      zcl_einv_rcm_cancel_tx=>gv_test_active,
      zcl_einv_rcm_cancel_tx=>gv_confirmed_test_active,
      zcl_einv_rcm_cancel_tx=>gv_confirmed_fault_at.

    ROLLBACK WORK.

    IF go_environment IS BOUND.
      go_environment->clear_doubles( ).
    ENDIF.

  ENDMETHOD.


  METHOD test_stage_only_re_vi.

    DATA lt_generation TYPE STANDARD TABLE OF zteinv_rcm_req WITH EMPTY KEY.
    DATA lt_irn TYPE STANDARD TABLE OF zei_invrefnum WITH EMPTY KEY.

    SELECT SINGLE * FROM zteinv_rcm_req
      WHERE bukrs = @gc_bukrs AND docno = @gc_docno
        AND doc_year = @gc_year AND doc_type = @gc_type
      INTO @DATA(ls_generation).
    SELECT SINGLE * FROM zei_invrefnum
      WHERE bukrs = @gc_bukrs AND docno = @gc_docno
        AND doc_year = @gc_year AND doc_type = @gc_type
      INTO @DATA(ls_irn).
    ls_generation-doc_type = 'VI'.
    ls_irn-doc_type = 'VI'.
    APPEND ls_generation TO lt_generation.
    APPEND ls_irn TO lt_irn.
    go_environment->insert_test_data( lt_generation ).
    go_environment->insert_test_data( lt_irn ).

    TYPES ty_doc_types TYPE STANDARD TABLE OF zei_invrefnum-doc_type WITH EMPTY KEY.
    DATA(lt_doc_types) = VALUE ty_doc_types( ( 'RE' ) ( 'VI' ) ).
    LOOP AT lt_doc_types INTO DATA(lv_type).
      DATA(ls_result) = zcl_einv_rcm_cancel_tx=>prepare_claim_image(
        im_bukrs = gc_bukrs
        im_docno = gc_docno
        im_year = gc_year
        im_type = lv_type
        im_reason = '1'
        im_remarks = 'Isolated staging test'
      ).
      cl_abap_unit_assert=>assert_true( act = ls_result-success msg = ls_result-message ).
      cl_abap_unit_assert=>assert_equals( exp = lv_type act = ls_result-claim-doc_type ).
      cl_abap_unit_assert=>assert_equals( exp = 'PROCESSING' act = ls_result-claim-req_status ).
    ENDLOOP.

    SELECT COUNT( * ) FROM zteinv_rcm_can INTO @DATA(lv_count).
    cl_abap_unit_assert=>assert_equals( exp = 0 act = lv_count ).

    DATA lt_json TYPE STANDARD TABLE OF ztsd_einv_json WITH EMPTY KEY.
    lt_json = VALUE #(
      ( client = sy-mandt bukrs = gc_bukrs docno = gc_docno
        doc_year = gc_year doc_type = 'VI' einv_json = gc_original_json )
    ).
    go_environment->insert_test_data( lt_json ).
    zcl_einv_rcm_cancel_tx=>gs_rap_next = ls_result-claim.
    DATA(ls_expected) = zcl_einv_rcm_cancel=>build_payload(
      im_irn = gc_irn
      im_reason = '1'
      im_remarks = 'Isolated staging test'
    ).
    cl_abap_unit_assert=>assert_true( act = ls_expected-success ).
    zcl_einv_rcm_cancel_tx=>gv_cancel_json = ls_expected-json_payload.
    cl_abap_unit_assert=>assert_initial(
      act = zcl_einv_rcm_cancel_tx=>write_rap_pending( )
    ).

    SELECT SINGLE einv_json, einv_can_json FROM ztsd_einv_json
      WHERE bukrs = @gc_bukrs AND docno = @gc_docno
        AND doc_year = @gc_year AND doc_type = 'VI'
      INTO @DATA(ls_json).
    cl_abap_unit_assert=>assert_equals(
      exp = gc_original_json act = CONV string( ls_json-einv_json )
    ).
    cl_abap_unit_assert=>assert_equals(
      exp = ls_expected-json_payload act = CONV string( ls_json-einv_can_json )
    ).

  ENDMETHOD.


  METHOD test_rap_writer_rollback.

    DATA(ls_result) = create_claim( ).
    cl_abap_unit_assert=>assert_true( act = ls_result-success msg = ls_result-message ).
    COMMIT WORK.

    SELECT SINGLE * FROM zei_invrefnum
      WHERE bukrs = @gc_bukrs AND docno = @gc_docno
        AND doc_year = @gc_year AND doc_type = @gc_type
      INTO @DATA(ls_irn).
    cl_abap_unit_assert=>assert_equals( exp = 0 act = sy-subrc ).

    "Only SQL doubles are used. Force failure on the second write.
    zcl_einv_rcm_cancel_tx=>gs_rap_irn = ls_irn.
    zcl_einv_rcm_cancel_tx=>gs_rap_before = ls_result-claim.
    zcl_einv_rcm_cancel_tx=>gs_rap_before-req_status = 'UNKNOWN'.
    zcl_einv_rcm_cancel_tx=>gs_rap_next = ls_result-claim.
    zcl_einv_rcm_cancel_tx=>gs_rap_next-req_status = 'CANCELLED'.
    zcl_einv_rcm_cancel_tx=>gs_rap_next-cancel_date = gc_cancel_date.
    DATA(lv_error) = zcl_einv_rcm_cancel_tx=>write_rap_pending( ).

    cl_abap_unit_assert=>assert_equals(
      exp = 'The cancellation result could not be saved.'
      act = lv_error
    ).
    ROLLBACK WORK.
    assert_irn_unchanged( ).
    assert_status( 'PROCESSING' ).
    zcl_einv_rcm_cancel_tx=>clear_rap_context( ).
    cl_abap_unit_assert=>assert_initial( act = zcl_einv_rcm_cancel_tx=>gs_rap_next ).
    cl_abap_unit_assert=>assert_initial( act = zcl_einv_rcm_cancel_tx=>gs_rap_before ).

  ENDMETHOD.


  METHOD test_rap_scope_required.

    DATA(ls_result) = zcl_einv_rcm_cancel_tx=>from_invoice(
      is_key = VALUE #(
        bukrs = gc_bukrs
        docno = gc_docno
        doc_year = gc_year
        doc_type = 'VI'
      )
      iv_purpose = 'Y'
    ).
    cl_abap_unit_assert=>assert_initial( act = ls_result-staged ).
    cl_abap_unit_assert=>assert_equals(
      exp = 'No valid invoice cancellation scope.'
      act = ls_result-message
    ).

  ENDMETHOD.

  METHOD create_claim.

    rs_result = zcl_einv_rcm_cancel_tx=>claim(
      im_bukrs   = gc_bukrs
      im_docno   = gc_docno
      im_year    = gc_year
      im_type    = gc_type
      im_reason  = '2'
      im_remarks = 'Unit test cancellation'
    ).

  ENDMETHOD.


  METHOD assert_status.

    SELECT SINGLE req_status
      FROM zteinv_rcm_can
      WHERE bukrs    = @gc_bukrs
        AND docno    = @gc_docno
        AND doc_year = @gc_year
        AND doc_type = @gc_type
      INTO @DATA(lv_status).

    cl_abap_unit_assert=>assert_equals( act = sy-subrc exp = 0 ).
    cl_abap_unit_assert=>assert_equals(
      act = CONV string( lv_status ) exp = im_status ).

  ENDMETHOD.


  METHOD assert_irn_unchanged.

    SELECT SINGLE * FROM zei_invrefnum
      WHERE bukrs    = @gc_bukrs
        AND docno    = @gc_docno
        AND doc_year = @gc_year
        AND doc_type = @gc_type
      INTO @DATA(ls_irn).

    cl_abap_unit_assert=>assert_equals( act = sy-subrc exp = 0 ).
    cl_abap_unit_assert=>assert_equals( act = ls_irn-irn_status exp = 'ACT' ).
    cl_abap_unit_assert=>assert_equals(
      act = CONV string( ls_irn-irn ) exp = gc_irn ).
    cl_abap_unit_assert=>assert_initial( act = ls_irn-cancel_date ).

    SELECT SINGLE req_status FROM zteinv_rcm_req
      WHERE bukrs    = @gc_bukrs
        AND docno    = @gc_docno
        AND doc_year = @gc_year
        AND doc_type = @gc_type
      INTO @DATA(lv_generation_status).

    cl_abap_unit_assert=>assert_equals( act = sy-subrc exp = 0 ).
    cl_abap_unit_assert=>assert_equals( act = lv_generation_status exp = 'SUCCESS' ).

  ENDMETHOD.


  METHOD test_guard.

    CLEAR zcl_einv_rcm_cancel_tx=>gv_test_active.
    DATA(ls_result) = create_claim( ).
    cl_abap_unit_assert=>assert_false( act = ls_result-success ).
    SELECT COUNT( * ) FROM zteinv_rcm_can INTO @DATA(lv_count).
    cl_abap_unit_assert=>assert_equals( act = lv_count exp = 0 ).

  ENDMETHOD.


  METHOD test_claim_duplicate.

    DATA(ls_first) = create_claim( ).
    cl_abap_unit_assert=>assert_true( act = ls_first-success msg = ls_first-message ).
    assert_status( 'PROCESSING' ).

    DATA(ls_second) = create_claim( ).
    cl_abap_unit_assert=>assert_false( act = ls_second-success ).
    SELECT COUNT( * ) FROM zteinv_rcm_can INTO @DATA(lv_count).
    cl_abap_unit_assert=>assert_equals( act = lv_count exp = 1 ).
    assert_irn_unchanged( ).

  ENDMETHOD.


  METHOD test_inactive_irn.

    UPDATE zei_invrefnum
      SET irn_status = 'CAN'
      WHERE bukrs    = @gc_bukrs
        AND docno    = @gc_docno
        AND doc_year = @gc_year
        AND doc_type = @gc_type.

    DATA(ls_result) = create_claim( ).
    cl_abap_unit_assert=>assert_false( act = ls_result-success ).
    SELECT COUNT( * ) FROM zteinv_rcm_can INTO @DATA(lv_count).
    cl_abap_unit_assert=>assert_equals( act = lv_count exp = 0 ).

  ENDMETHOD.


  METHOD test_timeout.

    DATA(ls_claim) = create_claim( ).
    cl_abap_unit_assert=>assert_true( act = ls_claim-success msg = ls_claim-message ).

    DATA(ls_http) = VALUE zcl_einv_rcm=>ty_http_result(
      status         = 'R'
      post_attempted = abap_true
      http_code      = 504
      response_body  = '<html>Gateway timeout</html>' ).

    DATA(ls_result) = zcl_einv_rcm_cancel_tx=>complete(
      is_claim = ls_claim-claim is_http = ls_http ).
    cl_abap_unit_assert=>assert_true( act = ls_result-success msg = ls_result-message ).
    assert_status( 'UNKNOWN' ).
    cl_abap_unit_assert=>assert_equals(
      act = ls_result-claim-error_code exp = 'HTTP_504' ).

    DATA(ls_replay) = zcl_einv_rcm_cancel_tx=>complete(
      is_claim = ls_claim-claim is_http = ls_http ).
    cl_abap_unit_assert=>assert_false( act = ls_replay-success ).

    DATA(ls_duplicate) = create_claim( ).
    cl_abap_unit_assert=>assert_false( act = ls_duplicate-success ).
    assert_irn_unchanged( ).

  ENDMETHOD.


  METHOD test_prep_error.

    DATA(ls_claim) = create_claim( ).
    cl_abap_unit_assert=>assert_true( act = ls_claim-success msg = ls_claim-message ).

    DATA(ls_result) = zcl_einv_rcm_cancel_tx=>complete(
      is_claim = ls_claim-claim
      is_http = VALUE #( status = 'E' post_attempted = abap_false ) ).
    cl_abap_unit_assert=>assert_true( act = ls_result-success msg = ls_result-message ).
    assert_status( 'PREP_ERROR' ).
    cl_abap_unit_assert=>assert_initial( act = ls_result-claim-post_attempted ).
    assert_irn_unchanged( ).

  ENDMETHOD.


  METHOD test_candidate_unknown.

    DATA(ls_claim) = create_claim( ).
    cl_abap_unit_assert=>assert_true( act = ls_claim-success msg = ls_claim-message ).

    DATA(lv_response) =
        `{"Status":1,"Data":{"Irn":"`
      && gc_irn
      && `","CancelDate":"2026-12-04 15:00:00"},`
      && `"ErrorDetails":null,"InfoDtls":null}`.

    DATA(ls_result) = zcl_einv_rcm_cancel_tx=>complete(
      is_claim = ls_claim-claim
      is_http = VALUE #(
        status         = 'R'
        post_attempted = abap_true
        http_code      = 200
        response_body  = lv_response ) ).

    cl_abap_unit_assert=>assert_true( act = ls_result-success msg = ls_result-message ).
    assert_status( 'UNKNOWN' ).
    cl_abap_unit_assert=>assert_equals(
      act = ls_result-claim-candidate_valid exp = abap_true msg = ls_result-claim-message ).
    cl_abap_unit_assert=>assert_equals(
      act = ls_result-claim-error_code exp = 'CONTRACT_UNVERIFIED' ).
    assert_irn_unchanged( ).

  ENDMETHOD.


  METHOD test_rollback.

    DATA(ls_claim) = create_claim( ).
    cl_abap_unit_assert=>assert_true( act = ls_claim-success msg = ls_claim-message ).

    "Commit isolated test data only; not called in RAP behavior.
    COMMIT WORK.
    assert_status( 'PROCESSING' ).

    DATA(ls_result) = zcl_einv_rcm_cancel_tx=>complete(
      is_claim = ls_claim-claim
      is_http = VALUE #(
        status         = 'R'
        post_attempted = abap_true
        http_code      = 504
        response_body  = '<html>Gateway timeout</html>' ) ).

    cl_abap_unit_assert=>assert_true( act = ls_result-success msg = ls_result-message ).
    assert_status( 'UNKNOWN' ).
    ROLLBACK WORK.
    assert_status( 'PROCESSING' ).
    assert_irn_unchanged( ).

  ENDMETHOD.


  METHOD build_confirmed_http.

    rs_http = VALUE #(
      status         = 'R'
      post_attempted = abap_true
      http_code      = 200
      response_body  =
          `{"Status":1,"Data":{"Irn":"`
        && gc_irn
        && `","CancelDate":"`
        && gc_cancel_date
        && `"},"ErrorDetails":null,"InfoDtls":null}` ).

  ENDMETHOD.


  METHOD test_confirmed_success.
    run_confirmed_case( im_fault = space ).
  ENDMETHOD.


  METHOD test_confirmed_fail_irn.
    run_confirmed_case( im_fault = '1' ).
  ENDMETHOD.


  METHOD test_confirmed_fail_claim.
    run_confirmed_case( im_fault = '2' ).
  ENDMETHOD.


  METHOD test_confirmed_guard.

    DATA(ls_claim) = create_claim( ).
    cl_abap_unit_assert=>assert_true( act = ls_claim-success msg = ls_claim-message ).
    CLEAR zcl_einv_rcm_cancel_tx=>gv_confirmed_test_active.

    DATA(ls_result) = zcl_einv_rcm_cancel_tx=>save_confirmed_test(
      is_claim = ls_claim-claim is_http = build_confirmed_http( ) ).

    cl_abap_unit_assert=>assert_false( act = ls_result-success ).
    cl_abap_unit_assert=>assert_false( act = ls_result-irn_written ).
    cl_abap_unit_assert=>assert_false( act = ls_result-claim_written ).
    cl_abap_unit_assert=>assert_equals(
      act = ls_result-message exp = 'Confirmed cancellation persistence is disabled.' ).
    assert_status( 'PROCESSING' ).
    assert_irn_unchanged( ).

  ENDMETHOD.


  METHOD run_confirmed_case.

    "STEP 01 - Verify additional SQL test isolation.
    cl_abap_unit_assert=>assert_bound( act = go_environment ).
    SELECT COUNT( * ) FROM ztsd_ei_log INTO @DATA(lv_initial_logs).
    SELECT COUNT( * ) FROM ztsd_einv_json INTO @DATA(lv_initial_json).
    cl_abap_unit_assert=>assert_equals(
      act = lv_initial_logs exp = 0 msg = 'Log isolation check failed.' ).
    cl_abap_unit_assert=>assert_equals(
      act = lv_initial_json exp = 0 msg = 'JSON isolation check failed.' ).

    "STEP 02 - Insert original generation log through test framework.
    "ZTSD_EI_LOG has one record per document, with METHOD not in the key.
    DATA lt_log TYPE STANDARD TABLE OF ztsd_ei_log WITH EMPTY KEY.
    lt_log = VALUE #(
      ( bukrs    = gc_bukrs
        docno    = gc_docno
        doc_year = gc_year
        doc_type = gc_type
        method   = 'GENERATE_IRN'
        erdat    = '20261203'
        uzeit    = '100000'
        status   = 'IRN Generated Successfully'
        message  = 'Original isolated generation log.' )
    ).
    go_environment->insert_test_data( lt_log ).

    "STEP 03 - Insert original JSON through test framework.
    DATA lt_json TYPE STANDARD TABLE OF ztsd_einv_json WITH EMPTY KEY.
    lt_json = VALUE #(
      ( client    = sy-mandt
        bukrs     = gc_bukrs
        docno     = gc_docno
        doc_year  = gc_year
        doc_type  = gc_type
        einv_json = gc_original_json )
    ).
    go_environment->insert_test_data( lt_json ).

    SELECT COUNT( * ) FROM ztsd_ei_log INTO @DATA(lv_logs).
    SELECT COUNT( * ) FROM ztsd_einv_json INTO @DATA(lv_json_count).
    cl_abap_unit_assert=>assert_equals( act = lv_logs exp = 1 ).
    cl_abap_unit_assert=>assert_equals( act = lv_json_count exp = 1 ).

    "STEP 04 - Capture original IRN before-image.
    SELECT SINGLE * FROM zei_invrefnum
      WHERE bukrs    = @gc_bukrs
        AND docno    = @gc_docno
        AND doc_year = @gc_year
        AND doc_type = @gc_type
      INTO @DATA(ls_irn_before).
    cl_abap_unit_assert=>assert_equals( act = sy-subrc exp = 0 ).

    "STEP 05 - Capture generation request before-image.
    SELECT SINGLE * FROM zteinv_rcm_req
      WHERE bukrs    = @gc_bukrs
        AND docno    = @gc_docno
        AND doc_year = @gc_year
        AND doc_type = @gc_type
      INTO @DATA(ls_gen_before).
    cl_abap_unit_assert=>assert_equals( act = sy-subrc exp = 0 ).

    "STEP 06 - Capture original generation log.
    SELECT SINGLE * FROM ztsd_ei_log
      WHERE bukrs    = @gc_bukrs
        AND docno    = @gc_docno
        AND doc_year = @gc_year
        AND doc_type = @gc_type
        AND method   = 'GENERATE_IRN'
      INTO @DATA(ls_log_before).
    cl_abap_unit_assert=>assert_equals( act = sy-subrc exp = 0 ).

    "STEP 07 - Acquire and commit cancellation claim in isolated doubles.
    DATA(ls_claim) = create_claim( ).
    cl_abap_unit_assert=>assert_true( act = ls_claim-success msg = ls_claim-message ).
    COMMIT WORK.
    assert_status( 'PROCESSING' ).

    "STEP 08 - Enable private confirmation context and one-shot fault.
    zcl_einv_rcm_cancel_tx=>gv_confirmed_test_active = abap_true.
    zcl_einv_rcm_cancel_tx=>gv_confirmed_fault_at = im_fault.
    DATA(ls_http) = build_confirmed_http( ).

    "STEP 09 - Execute two-write atomic cancellation writer.
    DATA(ls_result) = zcl_einv_rcm_cancel_tx=>save_confirmed_test(
      is_claim = ls_claim-claim is_http = ls_http ).
    DATA(ls_expected_irn) = ls_irn_before.

    IF im_fault IS INITIAL.

      "SUCCESS: both writes must succeed before commit.
      cl_abap_unit_assert=>assert_true( act = ls_result-success msg = ls_result-message ).
      cl_abap_unit_assert=>assert_true( act = ls_result-irn_written ).
      cl_abap_unit_assert=>assert_true( act = ls_result-claim_written ).
      cl_abap_unit_assert=>assert_false( act = ls_result-rollback_required ).
      COMMIT WORK.
      assert_status( 'CANCELLED' ).
      ls_expected_irn-irn_status = 'CAN'.
      ls_expected_irn-cancel_date = gc_cancel_date.

      "Verify cancellation audit information in the dedicated table.
      SELECT SINGLE * FROM zteinv_rcm_can
        WHERE bukrs    = @gc_bukrs
          AND docno    = @gc_docno
          AND doc_year = @gc_year
          AND doc_type = @gc_type
        INTO @DATA(ls_final_claim).
      cl_abap_unit_assert=>assert_equals( act = sy-subrc exp = 0 ).
      cl_abap_unit_assert=>assert_equals( act = ls_final_claim-attempt_count exp = 1 ).
      cl_abap_unit_assert=>assert_equals(
        act = CONV string( ls_final_claim-cancel_date ) exp = gc_cancel_date ).
      cl_abap_unit_assert=>assert_equals( act = ls_final_claim-post_attempted exp = abap_true ).
      cl_abap_unit_assert=>assert_equals( act = ls_final_claim-candidate_valid exp = abap_true ).
      cl_abap_unit_assert=>assert_equals( act = ls_final_claim-http_code exp = 200 ).
      cl_abap_unit_assert=>assert_equals(
        act = ls_final_claim-cancel_reason exp = ls_claim-claim-cancel_reason ).
      cl_abap_unit_assert=>assert_equals(
        act = ls_final_claim-cancel_remarks exp = ls_claim-claim-cancel_remarks ).

      "Repeated completion and duplicate claims must be rejected.
      DATA(ls_replay) = zcl_einv_rcm_cancel_tx=>save_confirmed_test(
        is_claim = ls_claim-claim is_http = ls_http ).
      cl_abap_unit_assert=>assert_false( act = ls_replay-success ).
      cl_abap_unit_assert=>assert_false( act = ls_replay-irn_written ).
      cl_abap_unit_assert=>assert_false( act = ls_replay-claim_written ).
      DATA(ls_repeat_claim) = create_claim( ).
      cl_abap_unit_assert=>assert_false( act = ls_repeat_claim-success ).

      SELECT SINGLE * FROM zteinv_rcm_can
        WHERE bukrs    = @gc_bukrs
          AND docno    = @gc_docno
          AND doc_year = @gc_year
          AND doc_type = @gc_type
        INTO @DATA(ls_replayed_claim).
      cl_abap_unit_assert=>assert_equals( act = sy-subrc exp = 0 ).
      cl_abap_unit_assert=>assert_equals( act = ls_replayed_claim exp = ls_final_claim ).

    ELSE.

      "FAILURE: a partial write must require rollback by the transaction owner.
      cl_abap_unit_assert=>assert_false( act = ls_result-success msg = ls_result-message ).
      cl_abap_unit_assert=>assert_true( act = ls_result-rollback_required ).
      cl_abap_unit_assert=>assert_true( act = ls_result-irn_written msg = ls_result-message ).
      cl_abap_unit_assert=>assert_initial(
        act = zcl_einv_rcm_cancel_tx=>gv_confirmed_fault_at
        msg = ls_result-message ).

      IF im_fault = '1'.
        "Fault after actual IRN update, before cancellation claim update.
        cl_abap_unit_assert=>assert_false( act = ls_result-claim_written ).
        assert_status( 'PROCESSING' ).
      ELSEIF im_fault = '2'.
        "Fault after both actual SQL updates, before final commit.
        cl_abap_unit_assert=>assert_true( act = ls_result-claim_written msg = ls_result-message ).
        assert_status( 'CANCELLED' ).
      ENDIF.

      SELECT SINGLE irn_status FROM zei_invrefnum
        WHERE bukrs    = @gc_bukrs
          AND docno    = @gc_docno
          AND doc_year = @gc_year
          AND doc_type = @gc_type
        INTO @DATA(lv_partial_status).
      cl_abap_unit_assert=>assert_equals( act = sy-subrc exp = 0 ).
      cl_abap_unit_assert=>assert_equals( act = lv_partial_status exp = 'CAN' ).

      "Rollback must restore the committed claim and original IRN.
      ROLLBACK WORK.
      assert_status( 'PROCESSING' ).
      SELECT SINGLE * FROM zteinv_rcm_can
        WHERE bukrs    = @gc_bukrs
          AND docno    = @gc_docno
          AND doc_year = @gc_year
          AND doc_type = @gc_type
        INTO @DATA(ls_claim_after).
      cl_abap_unit_assert=>assert_equals( act = sy-subrc exp = 0 ).
      cl_abap_unit_assert=>assert_equals(
        act = ls_claim_after exp = ls_claim-claim msg = 'Committed cancellation claim changed.' ).

    ENDIF.

    "STEP 10 - Compare complete IRN before/after images.
    SELECT SINGLE * FROM zei_invrefnum
      WHERE bukrs    = @gc_bukrs
        AND docno    = @gc_docno
        AND doc_year = @gc_year
        AND doc_type = @gc_type
      INTO @DATA(ls_irn_after).
    cl_abap_unit_assert=>assert_equals( act = sy-subrc exp = 0 ).
    cl_abap_unit_assert=>assert_equals(
      act = ls_irn_after exp = ls_expected_irn msg = 'Unexpected IRN record changes.' ).

    "STEP 11 - Original generation log must remain unchanged.
    SELECT SINGLE * FROM ztsd_ei_log
      WHERE bukrs    = @gc_bukrs
        AND docno    = @gc_docno
        AND doc_year = @gc_year
        AND doc_type = @gc_type
      INTO @DATA(ls_log_after).
    cl_abap_unit_assert=>assert_equals( act = sy-subrc exp = 0 ).
    cl_abap_unit_assert=>assert_equals(
      act = ls_log_after exp = ls_log_before msg = 'Original generation log was modified.' ).
    SELECT COUNT( * ) FROM ztsd_ei_log
      WHERE bukrs    = @gc_bukrs
        AND docno    = @gc_docno
        AND doc_year = @gc_year
        AND doc_type = @gc_type
        AND method   = 'CANCEL_IRN'
      INTO @DATA(lv_cancel_logs).
    cl_abap_unit_assert=>assert_equals( act = lv_cancel_logs exp = 0 ).

    "STEP 12 - Original generation request must remain unchanged.
    SELECT SINGLE * FROM zteinv_rcm_req
      WHERE bukrs    = @gc_bukrs
        AND docno    = @gc_docno
        AND doc_year = @gc_year
        AND doc_type = @gc_type
      INTO @DATA(ls_gen_after).
    cl_abap_unit_assert=>assert_equals( act = sy-subrc exp = 0 ).
    cl_abap_unit_assert=>assert_equals(
      act = ls_gen_after exp = ls_gen_before msg = 'Original generation request was modified.' ).

    "STEP 13 - Original invoice JSON must remain unchanged.
    SELECT SINGLE einv_json FROM ztsd_einv_json
      WHERE bukrs    = @gc_bukrs
        AND docno    = @gc_docno
        AND doc_year = @gc_year
        AND doc_type = @gc_type
      INTO @DATA(lv_json_after).
    cl_abap_unit_assert=>assert_equals( act = sy-subrc exp = 0 ).
    cl_abap_unit_assert=>assert_equals(
      act = lv_json_after exp = gc_original_json msg = 'Original invoice JSON was modified.' ).

    "STEP 14 - Clear private confirmation context.
    CLEAR:
      zcl_einv_rcm_cancel_tx=>gv_confirmed_test_active,
      zcl_einv_rcm_cancel_tx=>gv_confirmed_fault_at.

  ENDMETHOD.


  METHOD test_productive_disabled.
    "SETUP has activated the private isolated test context.
    "That context must not bypass the actual worker gate.
    cl_abap_unit_assert=>assert_true(
      act = zcl_einv_rcm_cancel_tx=>gv_test_active ).

    DATA(ls_result) = zcl_einv_rcm_cancel_tx=>run_productive(
      im_bukrs   = gc_bukrs
      im_docno   = gc_docno
      im_year    = gc_year
      im_type    = gc_type
      im_reason  = '2'
      im_remarks = 'Unit test worker block' ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-request_status exp = 'BLOCKED'
      msg = ls_result-message ).
    cl_abap_unit_assert=>assert_false( act = ls_result-claim_committed ).
    cl_abap_unit_assert=>assert_false( act = ls_result-post_attempted ).
    cl_abap_unit_assert=>assert_false( act = ls_result-result_committed ).
    SELECT COUNT( * ) FROM zteinv_rcm_can INTO @DATA(lv_count).
    cl_abap_unit_assert=>assert_equals( act = lv_count exp = 0 ).
    assert_irn_unchanged( ).
  ENDMETHOD.

ENDCLASS.

