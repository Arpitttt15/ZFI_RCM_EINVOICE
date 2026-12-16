CLASS ltc_rcm_exec DEFINITION DEFERRED.

CLASS zcl_http_einv_rcm_exec DEFINITION
  LOCAL FRIENDS ltc_rcm_exec.

CLASS ltc_rcm_exec DEFINITION FINAL
  FOR TESTING DURATION SHORT RISK LEVEL HARMLESS.

  PRIVATE SECTION.
    METHODS:
      setup,
      test_create_blocked FOR TESTING,
      test_cancel_blocked FOR TESTING,
      test_invalid_key FOR TESTING,
      test_synthetic_key FOR TESTING,
      test_invalid_operation FOR TESTING,
      test_invalid_cancel FOR TESTING,
      test_finalize_success FOR TESTING,
      test_finalize_unknown FOR TESTING,
      test_wrong_operation FOR TESTING.

    METHODS make_input
      RETURNING VALUE(rs_input) TYPE zcl_http_einv_rcm_exec=>ty_input.

    METHODS assert_no_effect
      IMPORTING is_result TYPE zcl_http_einv_rcm_exec=>ty_result.

ENDCLASS.

CLASS ltc_rcm_exec IMPLEMENTATION.

  METHOD setup.
    "The blocked production path must return before any database read,
    "write, commit or network request. Do not enable switches for tests.
    cl_abap_unit_assert=>assert_false(
      act = zcl_einv_rcm_request=>is_productive_enabled( ) ).
    cl_abap_unit_assert=>assert_false(
      act = zcl_einv_rcm=>is_live_irn_enabled( ) ).
    cl_abap_unit_assert=>assert_false(
      act = zcl_einv_rcm_cancel=>is_live_cancel_enabled( ) ).
  ENDMETHOD.

  METHOD make_input.
    "Syntactically valid but synthetic input. No real accounting document.
    rs_input = VALUE #(
      operation = 'CREATE' companycode = 'TST1'
      billingdocument = '9999999998' fiscalyear = '2099' ).
  ENDMETHOD.

  METHOD assert_no_effect.
    cl_abap_unit_assert=>assert_false( act = is_result-staging_confirmed ).
    cl_abap_unit_assert=>assert_false( act = is_result-claim_committed ).
    cl_abap_unit_assert=>assert_false( act = is_result-post_attempted ).
    cl_abap_unit_assert=>assert_false( act = is_result-result_committed ).
  ENDMETHOD.

  METHOD test_create_blocked.
    DATA(ls_result) = zcl_http_einv_rcm_exec=>execute_request( make_input( ) ).
    cl_abap_unit_assert=>assert_equals( act = ls_result-status exp = 'BLOCKED' ).
    cl_abap_unit_assert=>assert_equals( act = ls_result-http_code exp = 403 ).
    assert_no_effect( ls_result ).
  ENDMETHOD.

  METHOD test_cancel_blocked.
    DATA(ls_input) = make_input( ).
    ls_input-operation = 'CANCEL'.
    ls_input-cancelreason = '2'.
    ls_input-cancelremarks = 'Isolated unit test'.
    DATA(ls_result) = zcl_http_einv_rcm_exec=>execute_request( ls_input ).
    cl_abap_unit_assert=>assert_equals( act = ls_result-status exp = 'BLOCKED' ).
    cl_abap_unit_assert=>assert_equals( act = ls_result-http_code exp = 403 ).
    assert_no_effect( ls_result ).
  ENDMETHOD.

  METHOD test_invalid_key.
    DATA(ls_input) = make_input( ).
    ls_input-billingdocument = '12345678901'.
    DATA(ls_result) = zcl_http_einv_rcm_exec=>execute_request( ls_input ).
    cl_abap_unit_assert=>assert_equals( act = ls_result-status exp = 'INVALID_REQUEST' ).
    cl_abap_unit_assert=>assert_equals( act = ls_result-http_code exp = 400 ).
    assert_no_effect( ls_result ).
  ENDMETHOD.

  METHOD test_synthetic_key.
    DATA(ls_input) = make_input( ).
    ls_input-companycode = 'TST0'.
    ls_input-billingdocument = '9999999999'.
    DATA(ls_result) = zcl_http_einv_rcm_exec=>execute_request( ls_input ).
    cl_abap_unit_assert=>assert_equals( act = ls_result-status exp = 'INVALID_REQUEST' ).
    cl_abap_unit_assert=>assert_equals( act = ls_result-http_code exp = 400 ).
    assert_no_effect( ls_result ).
  ENDMETHOD.

  METHOD test_invalid_operation.
    DATA(ls_input) = make_input( ).
    ls_input-operation = 'RETRY'.
    DATA(ls_result) = zcl_http_einv_rcm_exec=>execute_request( ls_input ).
    cl_abap_unit_assert=>assert_equals( act = ls_result-status exp = 'INVALID_REQUEST' ).
    cl_abap_unit_assert=>assert_equals( act = ls_result-http_code exp = 400 ).
    assert_no_effect( ls_result ).
  ENDMETHOD.

  METHOD test_invalid_cancel.
    DATA(ls_input) = make_input( ).
    ls_input-operation = 'CANCEL'.
    ls_input-cancelreason = '9'.
    ls_input-cancelremarks = 'Isolated unit test'.
    DATA(ls_result) = zcl_http_einv_rcm_exec=>execute_request( ls_input ).
    cl_abap_unit_assert=>assert_equals( act = ls_result-http_code exp = 400 ).
    assert_no_effect( ls_result ).

    ls_input-cancelreason = '2'.
    ls_input-cancelremarks = `   `.
    ls_result = zcl_http_einv_rcm_exec=>execute_request( ls_input ).
    cl_abap_unit_assert=>assert_equals( act = ls_result-http_code exp = 400 ).
    assert_no_effect( ls_result ).

    ls_input-cancelremarks = repeat( val = 'A' occ = 101 ).
    ls_result = zcl_http_einv_rcm_exec=>execute_request( ls_input ).
    cl_abap_unit_assert=>assert_equals( act = ls_result-http_code exp = 400 ).
    assert_no_effect( ls_result ).
  ENDMETHOD.

  METHOD test_finalize_success.
    "Pure response classification, not a productive worker invocation.
    DATA(ls_result) = VALUE zcl_http_einv_rcm_exec=>ty_result(
      status = 'SUCCESS' staging_confirmed = abap_true
      claim_committed = abap_true post_attempted = abap_true
      result_committed = abap_true ).
    zcl_http_einv_rcm_exec=>finalize_result(
      EXPORTING im_operation = 'CREATE'
      CHANGING cs_result = ls_result ).
    cl_abap_unit_assert=>assert_equals( act = ls_result-http_code exp = 200 ).
    cl_abap_unit_assert=>assert_equals( act = ls_result-status exp = 'SUCCESS' ).

    ls_result-status = 'CANCELLED'.
    CLEAR ls_result-staging_confirmed.
    zcl_http_einv_rcm_exec=>finalize_result(
      EXPORTING im_operation = 'CANCEL'
      CHANGING cs_result = ls_result ).
    cl_abap_unit_assert=>assert_equals( act = ls_result-http_code exp = 200 ).
    cl_abap_unit_assert=>assert_equals( act = ls_result-status exp = 'CANCELLED' ).
  ENDMETHOD.

  METHOD test_finalize_unknown.
    DATA(ls_result) = VALUE zcl_http_einv_rcm_exec=>ty_result(
      status = 'SUCCESS' staging_confirmed = abap_true
      claim_committed = abap_true post_attempted = abap_true
      result_committed = abap_false ).
    zcl_http_einv_rcm_exec=>finalize_result(
      EXPORTING im_operation = 'CREATE'
      CHANGING cs_result = ls_result ).
    cl_abap_unit_assert=>assert_equals( act = ls_result-http_code exp = 409 ).
    cl_abap_unit_assert=>assert_equals( act = ls_result-status exp = 'UNKNOWN' ).

    ls_result-status = 'BLOCKED'.
    zcl_http_einv_rcm_exec=>finalize_result(
      EXPORTING im_operation = 'CREATE'
      CHANGING cs_result = ls_result ).
    cl_abap_unit_assert=>assert_equals( act = ls_result-status exp = 'UNKNOWN' ).
  ENDMETHOD.

  METHOD test_wrong_operation.
    DATA(ls_result) = VALUE zcl_http_einv_rcm_exec=>ty_result(
      status = 'CANCELLED' staging_confirmed = abap_true
      claim_committed = abap_true post_attempted = abap_true
      result_committed = abap_true ).
    zcl_http_einv_rcm_exec=>finalize_result(
      EXPORTING im_operation = 'CREATE'
      CHANGING cs_result = ls_result ).
    cl_abap_unit_assert=>assert_equals( act = ls_result-http_code exp = 409 ).
    cl_abap_unit_assert=>assert_equals( act = ls_result-status exp = 'UNKNOWN' ).
  ENDMETHOD.

ENDCLASS.

