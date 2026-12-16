CLASS zcl_einv_rcm_cancel_check DEFINITION
  PUBLIC
  FINAL
  CREATE PRIVATE.

  PUBLIC SECTION.

    CONSTANTS gc_limit_seconds
      TYPE i VALUE 86400.

    TYPES:
      BEGIN OF ty_result,
        allowed     TYPE abap_bool,
        age_seconds TYPE p LENGTH 8 DECIMALS 0,
        error_code  TYPE string,
        message     TYPE string,
      END OF ty_result.

    CLASS-METHODS check_window
      IMPORTING
        im_ack_date      TYPE string
        im_ack_zone      TYPE string
        im_now_utc       TYPE timestamp
      RETURNING
        VALUE(rs_result) TYPE ty_result.

  PROTECTED SECTION.

  PRIVATE SECTION.

    CONSTANTS gc_ist_offset
      TYPE i VALUE 19800.

ENDCLASS.



CLASS ZCL_EINV_RCM_CANCEL_CHECK IMPLEMENTATION.


  METHOD check_window.

    DATA:
      lv_date    TYPE d,
      lv_time    TYPE t,
      lv_ack_ts  TYPE timestamp,
      lv_offset  TYPE i.

    CLEAR rs_result.

    "==================================================
    " STEP 01 - Validate provider timezone
    "
    " IST = UTC + 05:30
    "
    " Timezone must be explicitly confirmed.
    " No default timezone assumption is permitted.
    "==================================================

    CASE im_ack_zone.

      WHEN 'IST'.

        lv_offset = gc_ist_offset.

      WHEN 'UTC'.

        lv_offset = 0.

      WHEN OTHERS.

        rs_result-error_code = 'TIMEZONE_UNVERIFIED'.

        rs_result-message =
          'Provider acknowledgment timezone is unverified.'.

        RETURN.

    ENDCASE.

    "==================================================
    " STEP 02 - Validate current UTC timestamp
    "==================================================

    IF im_now_utc IS INITIAL.

      rs_result-error_code = 'CURRENT_TIME_MISSING'.

      rs_result-message =
        'Current UTC timestamp is unavailable.'.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 03 - Validate acknowledgment format
    "
    " Supported format:
    " YYYY-MM-DD HH:MM:SS
    "==================================================

    IF strlen( im_ack_date ) <> 19.

      rs_result-error_code = 'INVALID_ACK_DATE'.

      rs_result-message =
        'Invalid acknowledgment timestamp length.'.

      RETURN.

    ENDIF.

    IF im_ack_date+4(1)  <> '-'
       OR im_ack_date+7(1)  <> '-'
       OR im_ack_date+10(1) <> ` `
       OR im_ack_date+13(1) <> ':'
       OR im_ack_date+16(1) <> ':'.

      rs_result-error_code = 'INVALID_ACK_DATE'.

      rs_result-message =
        'Invalid acknowledgment timestamp format.'.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 04 - Extract date and time
    "==================================================

    DATA(lv_date_text) =
        im_ack_date+0(4)
      && im_ack_date+5(2)
      && im_ack_date+8(2).

    DATA(lv_time_text) =
        im_ack_date+11(2)
      && im_ack_date+14(2)
      && im_ack_date+17(2).

    IF lv_date_text CN '0123456789'
       OR lv_time_text CN '0123456789'
       OR lv_date_text = '00000000'.

      rs_result-error_code = 'INVALID_ACK_DATE'.

      rs_result-message =
        'Acknowledgment timestamp contains invalid values.'.

      RETURN.

    ENDIF.

    IF lv_time_text+0(2) > '23'
       OR lv_time_text+2(2) > '59'
       OR lv_time_text+4(2) > '59'.

      rs_result-error_code = 'INVALID_ACK_DATE'.

      rs_result-message =
        'Acknowledgment time is invalid.'.

      RETURN.

    ENDIF.

    lv_date = lv_date_text.
    lv_time = lv_time_text.

    TRY.

        "==============================================
        " STEP 05 - Validate calendar date and time
        "
        " Interpret the wall-clock value temporarily
        " as UTC for deterministic arithmetic.
        "
        " Provider timezone offset is applied below.
        "==============================================

        CONVERT DATE lv_date
                TIME lv_time
                INTO TIME STAMP lv_ack_ts
                TIME ZONE 'UTC'.

        IF sy-subrc <> 0
           OR lv_ack_ts IS INITIAL.

          rs_result-error_code = 'INVALID_ACK_DATE'.

          rs_result-message =
            'Acknowledgment calendar date is invalid.'.

          RETURN.

        ENDIF.

        "==============================================
        " STEP 06 - Calculate elapsed seconds
        "
        " Actual UTC acknowledgment:
        " Local acknowledgment - timezone offset
        "
        " Age:
        " Current UTC - local acknowledgment + offset
        "==============================================

        rs_result-age_seconds =
          cl_abap_tstmp=>subtract(
            tstmp1 = im_now_utc
            tstmp2 = lv_ack_ts
          ) + lv_offset.

      CATCH cx_root.

        rs_result-error_code = 'TIMESTAMP_ERROR'.

        rs_result-message =
          'Cancellation timestamp calculation failed.'.

        RETURN.

    ENDTRY.

    "==================================================
    " STEP 07 - Reject future acknowledgment
    "==================================================

    IF rs_result-age_seconds < 0.

      rs_result-error_code = 'ACK_IN_FUTURE'.

      rs_result-message =
        'Acknowledgment timestamp is in the future.'.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 08 - Enforce 24-hour cancellation limit
    "==================================================

    IF rs_result-age_seconds >= gc_limit_seconds.

      rs_result-error_code = 'CANCEL_WINDOW_EXPIRED'.

      rs_result-message =
        'IRN cancellation time limit has expired.'.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 09 - Time-window check passed
    "
    " This does not authorize live cancellation.
    " Other eligibility checks remain mandatory.
    "==================================================

    rs_result-allowed = abap_true.

    rs_result-message =
      'IRN is within the cancellation time window.'.

  ENDMETHOD.
ENDCLASS.
