CLASS ltc_cancel_check DEFINITION
  FINAL
  FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.

  PRIVATE SECTION.

    METHODS:

      test_within_utc     FOR TESTING,
      test_last_second    FOR TESTING,
      test_exact_limit    FOR TESTING,
      test_expired        FOR TESTING,
      test_future_ack     FOR TESTING,
      test_ist_cross_day  FOR TESTING,
      test_invalid_stamp  FOR TESTING,
      test_unknown_zone   FOR TESTING,
      test_missing_now    FOR TESTING.

ENDCLASS.



CLASS ltc_cancel_check IMPLEMENTATION.

  METHOD test_within_utc.

    DATA(ls_result) =
      zcl_einv_rcm_cancel_check=>check_window(
        im_ack_date = '2026-12-04 10:00:00'
        im_ack_zone = 'UTC'
        im_now_utc  = '20261204150000'
      ).

    cl_abap_unit_assert=>assert_true(
      act = ls_result-allowed
      msg = ls_result-message
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-age_seconds
      exp = 18000
    ).

    cl_abap_unit_assert=>assert_initial(
      act = ls_result-error_code
    ).

  ENDMETHOD.



  METHOD test_last_second.

    DATA(ls_result) =
      zcl_einv_rcm_cancel_check=>check_window(
        im_ack_date = '2026-12-03 15:00:00'
        im_ack_zone = 'UTC'
        im_now_utc  = '20261204145959'
      ).

    cl_abap_unit_assert=>assert_true(
      act = ls_result-allowed
      msg = ls_result-message
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-age_seconds
      exp = 86399
    ).

  ENDMETHOD.



  METHOD test_exact_limit.

    DATA(ls_result) =
      zcl_einv_rcm_cancel_check=>check_window(
        im_ack_date = '2026-12-03 15:00:00'
        im_ack_zone = 'UTC'
        im_now_utc  = '20261204150000'
      ).

    cl_abap_unit_assert=>assert_false(
      act = ls_result-allowed
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-age_seconds
      exp = 86400
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-error_code
      exp = 'CANCEL_WINDOW_EXPIRED'
    ).

  ENDMETHOD.



  METHOD test_expired.

    DATA(ls_result) =
      zcl_einv_rcm_cancel_check=>check_window(
        im_ack_date = '2026-12-03 15:00:00'
        im_ack_zone = 'UTC'
        im_now_utc  = '20261204150001'
      ).

    cl_abap_unit_assert=>assert_false(
      act = ls_result-allowed
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-age_seconds
      exp = 86401
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-error_code
      exp = 'CANCEL_WINDOW_EXPIRED'
    ).

  ENDMETHOD.



  METHOD test_future_ack.

    DATA(ls_result) =
      zcl_einv_rcm_cancel_check=>check_window(
        im_ack_date = '2026-12-04 15:00:01'
        im_ack_zone = 'UTC'
        im_now_utc  = '20261204150000'
      ).

    cl_abap_unit_assert=>assert_false(
      act = ls_result-allowed
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-age_seconds
      exp = -1
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-error_code
      exp = 'ACK_IN_FUTURE'
    ).

  ENDMETHOD.



  METHOD test_ist_cross_day.

    "2026-12-04 00:10:00 IST corresponds to
    "2026-12-03 18:40:00 UTC.

    DATA(ls_result) =
      zcl_einv_rcm_cancel_check=>check_window(
        im_ack_date = '2026-12-04 00:10:00'
        im_ack_zone = 'IST'
        im_now_utc  = '20261204183959'
      ).

    cl_abap_unit_assert=>assert_true(
      act = ls_result-allowed
      msg = ls_result-message
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-age_seconds
      exp = 86399
    ).

  ENDMETHOD.



  METHOD test_invalid_stamp.

    DATA lt_invalid
      TYPE STANDARD TABLE OF string WITH EMPTY KEY.

    lt_invalid = VALUE #(
      ( `` )
      ( `2026-02-31 15:00:00` )
      ( `2026-02-29 15:00:00` )
      ( `2026-12-04 25:00:00` )
      ( `2026-12-04 15:60:00` )
      ( `2026-12-04 15:00:60` )
      ( `2026-12-04T15:00:00` )
      ( `2026-AA-04 15:00:00` )
      ( `0000-00-00 00:00:00` )
    ).

    LOOP AT lt_invalid INTO DATA(lv_invalid).

      DATA(ls_result) =
        zcl_einv_rcm_cancel_check=>check_window(
          im_ack_date = lv_invalid
          im_ack_zone = 'UTC'
          im_now_utc  = '20261204150000'
        ).

      cl_abap_unit_assert=>assert_false(
        act = ls_result-allowed
        msg = |Invalid timestamp accepted: { lv_invalid }|
      ).

      cl_abap_unit_assert=>assert_equals(
        act = ls_result-error_code
        exp = 'INVALID_ACK_DATE'
        msg = |Timestamp: { lv_invalid }|
      ).

    ENDLOOP.

  ENDMETHOD.



  METHOD test_unknown_zone.

    DATA(ls_result) =
      zcl_einv_rcm_cancel_check=>check_window(
        im_ack_date = '2026-12-04 10:00:00'
        im_ack_zone = ''
        im_now_utc  = '20261204150000'
      ).

    cl_abap_unit_assert=>assert_false(
      act = ls_result-allowed
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-error_code
      exp = 'TIMEZONE_UNVERIFIED'
    ).

  ENDMETHOD.



  METHOD test_missing_now.

    DATA lv_now TYPE timestamp.

    DATA(ls_result) =
      zcl_einv_rcm_cancel_check=>check_window(
        im_ack_date = '2026-12-04 10:00:00'
        im_ack_zone = 'UTC'
        im_now_utc  = lv_now
      ).

    cl_abap_unit_assert=>assert_false(
      act = ls_result-allowed
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-error_code
      exp = 'CURRENT_TIME_MISSING'
    ).

  ENDMETHOD.

ENDCLASS.
