CLASS ltc_cancel_map DEFINITION
  FINAL
  FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.

  PRIVATE SECTION.

    CONSTANTS gc_irn TYPE string VALUE
      '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef'.

    METHODS:
      test_candidate       FOR TESTING,
      test_irn_mismatch    FOR TESTING,
      test_missing_date    FOR TESTING,
      test_invalid_date    FOR TESTING,
      test_provider_error  FOR TESTING,
      test_timeout         FOR TESTING,
      test_invalid_json    FOR TESTING,
      test_blocked         FOR TESTING,
      test_prep_error      FOR TESTING.

    METHODS test_recovery_unverified FOR TESTING.

    METHODS build_response
      IMPORTING
        im_irn         TYPE string
        im_date        TYPE string
      RETURNING
        VALUE(rv_json) TYPE string.

    METHODS:
      test_flat_candidate      FOR TESTING,
      test_flat_reverse_order  FOR TESTING,
      test_flat_irn_mismatch   FOR TESTING,
      test_flat_invalid_date   FOR TESTING,
      test_flat_missing_date   FOR TESTING,
      test_flat_mixed_response FOR TESTING,
      test_flat_duplicate_key  FOR TESTING,
      test_flat_recovery       FOR TESTING.

    METHODS map_flat_response
      IMPORTING
        im_json          TYPE string
        im_expected_irn  TYPE string DEFAULT gc_irn
        iv_recovery      TYPE abap_bool DEFAULT abap_false
      RETURNING
        VALUE(rs_result) TYPE zcl_einv_rcm_cancel_map=>ty_result.

ENDCLASS.



CLASS ltc_cancel_map IMPLEMENTATION.

  METHOD build_response.

    rv_json =
        `{"Status":1,"Data":{"Irn":"`
      && im_irn
      && `","CancelDate":"`
      && im_date
      && `"},"ErrorDetails":null,"InfoDtls":null}`.

  ENDMETHOD.

  METHOD test_recovery_unverified.

    DATA(ls_status_only) =
      zcl_einv_rcm_cancel_map=>map_response(
        im_expected_irn = gc_irn
        iv_recovery     = abap_true
        is_http = VALUE #(
          status         = 'R'
          http_code      = 200
          post_attempted = abap_true
          response_body  =
            `{"Status":1,"Data":{"Irn":"`
            && gc_irn
            && `","Status":"CANCELLED"},"ErrorDetails":null}`
        )
      ).

    cl_abap_unit_assert=>assert_equals(
      exp = zcl_einv_rcm_cancel_map=>gc_unknown
      act = ls_status_only-outcome
    ).

    cl_abap_unit_assert=>assert_initial(
      act = ls_status_only-cancel_date
    ).

    DATA(ls_candidate) =
      zcl_einv_rcm_cancel_map=>map_response(
        im_expected_irn = gc_irn
        iv_recovery     = abap_true
        is_http = VALUE #(
          status         = 'R'
          http_code      = 200
          post_attempted = abap_true
          response_body  = build_response(
            im_irn  = gc_irn
            im_date = '2026-12-04 15:00:00'
          )
        )
      ).

    cl_abap_unit_assert=>assert_equals(
      exp = zcl_einv_rcm_cancel_map=>gc_unknown
      act = ls_candidate-outcome
    ).

    cl_abap_unit_assert=>assert_equals(
      exp = 'CONTRACT_UNVERIFIED'
      act = ls_candidate-error_code
    ).

  ENDMETHOD.

  METHOD test_candidate.

    DATA(ls_result) =
      zcl_einv_rcm_cancel_map=>map_response(
        im_expected_irn = gc_irn
        is_http = VALUE #(
          status         = 'R'
          post_attempted = abap_true
          http_code      = 200
          response_body  = build_response(
            im_irn  = gc_irn
            im_date = '2026-12-04 15:00:00'
          )
        )
      ).

    cl_abap_unit_assert=>assert_true(
      act = ls_result-candidate_valid
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-irn
      exp = gc_irn
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-cancel_date
      exp = '2026-12-04 15:00:00'
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-outcome
      exp = 'U'
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-error_code
      exp = 'CONTRACT_UNVERIFIED'
    ).

  ENDMETHOD.



  METHOD test_irn_mismatch.

    DATA(lv_other_irn) =
      repeat( val = 'A' occ = 64 ).

    DATA(ls_result) =
      zcl_einv_rcm_cancel_map=>map_response(
        im_expected_irn = gc_irn
        is_http = VALUE #(
          status         = 'R'
          post_attempted = abap_true
          http_code      = 200
          response_body  = build_response(
            im_irn  = lv_other_irn
            im_date = '2026-12-04 15:00:00'
          )
        )
      ).

    cl_abap_unit_assert=>assert_false(
      act = ls_result-candidate_valid
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-error_code
      exp = 'IRN_MISMATCH'
    ).

  ENDMETHOD.



  METHOD test_missing_date.

    DATA(ls_result) =
      zcl_einv_rcm_cancel_map=>map_response(
        im_expected_irn = gc_irn
        is_http = VALUE #(
          status         = 'R'
          post_attempted = abap_true
          http_code      = 200
          response_body  = build_response(
            im_irn  = gc_irn
            im_date = ''
          )
        )
      ).

    cl_abap_unit_assert=>assert_false(
      act = ls_result-candidate_valid
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-error_code
      exp = 'INVALID_CANCEL_DATE'
    ).

  ENDMETHOD.



  METHOD test_invalid_date.

    DATA(ls_result) =
      zcl_einv_rcm_cancel_map=>map_response(
        im_expected_irn = gc_irn
        is_http = VALUE #(
          status         = 'R'
          post_attempted = abap_true
          http_code      = 200
          response_body  = build_response(
            im_irn  = gc_irn
            im_date = '2026-02-31 15:00:00'
          )
        )
      ).

    cl_abap_unit_assert=>assert_false(
      act = ls_result-candidate_valid
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-error_code
      exp = 'INVALID_CANCEL_DATE'
    ).

  ENDMETHOD.



  METHOD test_provider_error.

    DATA(ls_result) =
      zcl_einv_rcm_cancel_map=>map_response(
        im_expected_irn = gc_irn
        is_http = VALUE #(
          status         = 'R'
          post_attempted = abap_true
          http_code      = 200
          response_body  =
            `{"Status":0,"Data":null,`
            && `"ErrorDetails":[{"ErrorCode":"TEST",`
            && `"ErrorMessage":"Cancellation rejected"}]}`
        )
      ).

    cl_abap_unit_assert=>assert_false(
      act = ls_result-candidate_valid
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-outcome
      exp = 'U'
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-error_code
      exp = 'PROVIDER_NOT_CONFIRMED'
    ).

  ENDMETHOD.



  METHOD test_timeout.

    DATA(ls_result) =
      zcl_einv_rcm_cancel_map=>map_response(
        im_expected_irn = gc_irn
        is_http = VALUE #(
          status         = 'R'
          post_attempted = abap_true
          http_code      = 504
          response_body  = `<html>Gateway timeout</html>`
        )
      ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-outcome
      exp = 'U'
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-error_code
      exp = 'HTTP_504'
    ).

    cl_abap_unit_assert=>assert_false(
      act = ls_result-candidate_valid
    ).

  ENDMETHOD.



  METHOD test_invalid_json.

    DATA(ls_result) =
      zcl_einv_rcm_cancel_map=>map_response(
        im_expected_irn = gc_irn
        is_http = VALUE #(
          status         = 'R'
          post_attempted = abap_true
          http_code      = 200
          response_body  = `{"Status":`
        )
      ).

    cl_abap_unit_assert=>assert_false(
      act = ls_result-candidate_valid
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-outcome
      exp = 'U'
    ).

  ENDMETHOD.



  METHOD test_blocked.

    DATA(ls_result) =
      zcl_einv_rcm_cancel_map=>map_response(
        im_expected_irn = gc_irn
        is_http = VALUE #(
          status         = 'B'
          post_attempted = abap_false
        )
      ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-outcome
      exp = 'B'
    ).

    cl_abap_unit_assert=>assert_false(
      act = ls_result-candidate_valid
    ).

  ENDMETHOD.



  METHOD test_prep_error.

    DATA(ls_result) =
      zcl_einv_rcm_cancel_map=>map_response(
        im_expected_irn = gc_irn
        is_http = VALUE #(
          status         = 'E'
          post_attempted = abap_false
        )
      ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-outcome
      exp = 'E'
    ).

    cl_abap_unit_assert=>assert_false(
      act = ls_result-candidate_valid
    ).

  ENDMETHOD.

  METHOD map_flat_response.

    rs_result =
      zcl_einv_rcm_cancel_map=>map_response(
        im_expected_irn = im_expected_irn
        iv_recovery     = iv_recovery
        is_http = VALUE #(
          status         = 'R'
          post_attempted = abap_true
          http_code      = 200
          response_body  = im_json
        )
      ).

  ENDMETHOD.


  METHOD test_flat_candidate.

    "Actual ExpoundTax sandbox response captured
    "on 10.12.2026.

    CONSTANTS lc_actual_irn TYPE string VALUE
      'caab52eabc2c467de6992779b6e5ac025711199d390ced8063abe9148bd38913'.

    DATA(ls_result) = map_flat_response(
      im_expected_irn = lc_actual_irn
      im_json =
          `{"Irn":"`
        && lc_actual_irn
        && `","CancelDate":"2026-12-10 18:48:00"}`
    ).

    cl_abap_unit_assert=>assert_true(
      act = ls_result-candidate_valid
    ).

    cl_abap_unit_assert=>assert_equals(
      exp = lc_actual_irn
      act = ls_result-irn
    ).

    cl_abap_unit_assert=>assert_equals(
      exp = '2026-12-10 18:48:00'
      act = ls_result-cancel_date
    ).

    cl_abap_unit_assert=>assert_equals(
      exp = 200
      act = ls_result-http_code
    ).

    cl_abap_unit_assert=>assert_equals(
  exp = 'S'
  act = ls_result-outcome
).

    cl_abap_unit_assert=>assert_initial(
      act = ls_result-error_code
    ).

  ENDMETHOD.


  METHOD test_flat_reverse_order.

    DATA(ls_result) = map_flat_response(
      im_json =
          `{ "CancelDate" : "2026-12-10 18:48:00",`
        && ` "Irn" : "`
        && gc_irn
        && `" }`
    ).

    cl_abap_unit_assert=>assert_true(
      act = ls_result-candidate_valid
    ).

    cl_abap_unit_assert=>assert_equals(
      exp = gc_irn
      act = ls_result-irn
    ).

    cl_abap_unit_assert=>assert_equals(
  exp = 'S'
  act = ls_result-outcome
).

    cl_abap_unit_assert=>assert_initial(
      act = ls_result-error_code
    ).

  ENDMETHOD.


  METHOD test_flat_irn_mismatch.

    DATA(lv_other_irn) =
      repeat( val = 'A' occ = 64 ).

    DATA(ls_result) = map_flat_response(
      im_json =
          `{"Irn":"`
        && lv_other_irn
        && `","CancelDate":"2026-12-10 18:48:00"}`
    ).

    cl_abap_unit_assert=>assert_false(
      act = ls_result-candidate_valid
    ).

    cl_abap_unit_assert=>assert_equals(
      exp = 'IRN_MISMATCH'
      act = ls_result-error_code
    ).

    cl_abap_unit_assert=>assert_equals(
      exp = zcl_einv_rcm_cancel_map=>gc_unknown
      act = ls_result-outcome
    ).

  ENDMETHOD.


  METHOD test_flat_invalid_date.

    DATA(ls_result) = map_flat_response(
      im_json =
          `{"Irn":"`
        && gc_irn
        && `","CancelDate":"2026-02-31 18:48:00"}`
    ).

    cl_abap_unit_assert=>assert_false(
      act = ls_result-candidate_valid
    ).

    cl_abap_unit_assert=>assert_equals(
      exp = 'INVALID_CANCEL_DATE'
      act = ls_result-error_code
    ).

    cl_abap_unit_assert=>assert_initial(
      act = ls_result-cancel_date
    ).

    cl_abap_unit_assert=>assert_equals(
      exp = zcl_einv_rcm_cancel_map=>gc_unknown
      act = ls_result-outcome
    ).

  ENDMETHOD.


  METHOD test_flat_missing_date.

    DATA(ls_result) = map_flat_response(
      im_json =
          `{"Irn":"`
        && gc_irn
        && `"}`
    ).

    cl_abap_unit_assert=>assert_false(
      act = ls_result-candidate_valid
    ).

    cl_abap_unit_assert=>assert_initial(
      act = ls_result-cancel_date
    ).

    cl_abap_unit_assert=>assert_equals(
      exp = zcl_einv_rcm_cancel_map=>gc_unknown
      act = ls_result-outcome
    ).

  ENDMETHOD.


  METHOD test_flat_mixed_response.

    DATA(ls_result) = map_flat_response(
      im_json =
          `{"Status":1,"Irn":"`
        && gc_irn
        && `","CancelDate":"2026-12-10 18:48:00",`
        && `"Data":{"Irn":"`
        && gc_irn
        && `","CancelDate":"2026-12-10 18:48:00"},`
        && `"ErrorDetails":null}`
    ).

    cl_abap_unit_assert=>assert_false(
      act = ls_result-candidate_valid
    ).

    cl_abap_unit_assert=>assert_initial(
      act = ls_result-cancel_date
    ).

    cl_abap_unit_assert=>assert_equals(
      exp = zcl_einv_rcm_cancel_map=>gc_unknown
      act = ls_result-outcome
    ).

  ENDMETHOD.


  METHOD test_flat_duplicate_key.

    DATA(ls_result) = map_flat_response(
      im_json =
          `{"Irn":"`
        && gc_irn
        && `","CancelDate":"2026-12-10 18:48:00",`
        && `"CancelDate":"2026-12-10 19:48:00"}`
    ).

    cl_abap_unit_assert=>assert_false(
      act = ls_result-candidate_valid
    ).

    cl_abap_unit_assert=>assert_initial(
      act = ls_result-cancel_date
    ).

    cl_abap_unit_assert=>assert_equals(
      exp = zcl_einv_rcm_cancel_map=>gc_unknown
      act = ls_result-outcome
    ).

  ENDMETHOD.


  METHOD test_flat_recovery.

    DATA(ls_result) = map_flat_response(
      iv_recovery = abap_true
      im_json =
          `{"Irn":"`
        && gc_irn
        && `","CancelDate":"2026-12-10 18:48:00"}`
    ).

    cl_abap_unit_assert=>assert_true(
      act = ls_result-candidate_valid
    ).

    cl_abap_unit_assert=>assert_equals(
      exp = zcl_einv_rcm_cancel_map=>gc_unknown
      act = ls_result-outcome
    ).

    cl_abap_unit_assert=>assert_equals(
      exp = 'CONTRACT_UNVERIFIED'
      act = ls_result-error_code
    ).

  ENDMETHOD.

ENDCLASS.
