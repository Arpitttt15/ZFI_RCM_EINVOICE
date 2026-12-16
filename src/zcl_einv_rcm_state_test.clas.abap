
CLASS zcl_einv_rcm_state_test DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.

    INTERFACES if_oo_adt_classrun.

  PRIVATE SECTION.

    CONSTANTS:

      gc_bukrs TYPE bukrs
        VALUE '1000',

      gc_docno TYPE zei_j_1ig_docno
        VALUE '5100000040',

      gc_year TYPE gjahr
        VALUE '2026',

      gc_type TYPE zei_invrefnum-doc_type
        VALUE 'RE',

      gc_irn TYPE string
        VALUE
        '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',

      gc_separator TYPE string
        VALUE '=================================================='.


    TYPES:

      BEGIN OF ty_counts,
        json_count    TYPE i,
        request_count TYPE i,
        irn_count     TYPE i,
        log_count     TYPE i,
      END OF ty_counts.


    METHODS get_counts
      RETURNING VALUE(rs_counts) TYPE ty_counts.


    METHODS run_case

      IMPORTING
        io_out       TYPE REF TO if_oo_adt_classrun_out
        iv_http_code TYPE i
        iv_response  TYPE string
        iv_expected  TYPE zteinv_rcm_req-req_status

      RETURNING
        VALUE(rv_passed) TYPE abap_bool.


ENDCLASS.



CLASS ZCL_EINV_RCM_STATE_TEST IMPLEMENTATION.


  METHOD get_counts.

    SELECT COUNT( * )
      FROM zteinv_rcm_req
      WHERE bukrs    = @gc_bukrs
        AND docno    = @gc_docno
        AND doc_year = @gc_year
        AND doc_type = @gc_type
      INTO @rs_counts-request_count.


    SELECT COUNT( * )
      FROM ztsd_einv_json
      WHERE bukrs    = @gc_bukrs
        AND docno    = @gc_docno
        AND doc_year = @gc_year
        AND doc_type = @gc_type
      INTO @rs_counts-json_count.


    SELECT COUNT( * )
      FROM zei_invrefnum
      WHERE bukrs    = @gc_bukrs
        AND docno    = @gc_docno
        AND doc_year = @gc_year
        AND doc_type = @gc_type
      INTO @rs_counts-irn_count.


    SELECT COUNT( * )
      FROM ztsd_ei_log
      WHERE bukrs    = @gc_bukrs
        AND docno    = @gc_docno
        AND doc_year = @gc_year
        AND doc_type = @gc_type
      INTO @rs_counts-log_count.

  ENDMETHOD.


  METHOD run_case.

    rv_passed = abap_false.

    io_out->write( gc_separator ).

    io_out->write(
      |Expected Status: { iv_expected }|
    ).


    "==================================================
    " STEP 01 - Initial database verification
    "==================================================

    DATA(ls_before) = get_counts( ).

    IF ls_before IS NOT INITIAL.

      io_out->write(
        'TEST STOPPED: Existing records found.'
      ).

      RETURN.

    ENDIF.


    "==================================================
    " STEP 02 - Stage simulation request
    "==================================================

    DATA(lo_request) =
      NEW zcl_einv_rcm_request( ).

    DATA(ls_stage) =
      lo_request->stage_simulation(
        im_bukrs = gc_bukrs
        im_docno = gc_docno
        im_year  = gc_year
      ).


    IF ls_stage-status <>
       zcl_einv_rcm_request=>gc_success.

      ROLLBACK ENTITIES.

      io_out->write( ls_stage-message ).

      io_out->write(
        'Request staging failed.'
      ).

      RETURN.

    ENDIF.

    io_out->write(
      'Simulation request staged.'
    ).


    "==================================================
    " STEP 03 - Execute request lifecycle action
    "==================================================

    MODIFY ENTITIES OF zi_einv_rcm_req

      ENTITY RcmRequest

      EXECUTE RunSimulation

      FROM VALUE #(
        (
          CompanyCode        = gc_bukrs
          AccountingDocument = gc_docno
          FiscalYear         = gc_year
          DocumentType       = gc_type

          %param-HttpCode     = iv_http_code
          %param-ResponseBody = iv_response
        )
      )

      FAILED DATA(ls_action_failed)
      REPORTED DATA(ls_action_reported).


    LOOP AT ls_action_reported-rcmrequest
      INTO DATA(ls_action_msg).

      IF ls_action_msg-%msg IS BOUND.

        io_out->write(
          ls_action_msg-%msg->if_message~get_text( )
        ).

      ENDIF.

    ENDLOOP.


    IF ls_action_failed IS NOT INITIAL.

      ROLLBACK ENTITIES.

      io_out->write(
        'Simulation action failed.'
      ).

      RETURN.

    ENDIF.


    "==================================================
    " STEP 04 - Read updated RAP request buffer
    "==================================================

    READ ENTITIES OF zi_einv_rcm_req

      ENTITY RcmRequest

      ALL FIELDS

      WITH VALUE #(
        (
          CompanyCode        = gc_bukrs
          AccountingDocument = gc_docno
          FiscalYear         = gc_year
          DocumentType       = gc_type
        )
      )

      RESULT DATA(lt_requests)
      FAILED DATA(ls_read_failed).


    IF ls_read_failed IS NOT INITIAL
       OR lines( lt_requests ) <> 1.

      ROLLBACK ENTITIES.

      io_out->write(
        'Request buffer read failed.'
      ).

      RETURN.

    ENDIF.


    DATA(ls_request) = lt_requests[ 1 ].

    io_out->write(
      |Actual Status : { ls_request-RequestStatus }|
    ).

    io_out->write(
      |Processing Mode: { ls_request-ProcessingMode }|
    ).

    io_out->write(
      |Attempt Count : { ls_request-AttemptCount }|
    ).


    IF ls_request-RequestStatus <> iv_expected
       OR ls_request-ProcessingMode <> 'T'
       OR ls_request-AttemptCount <> 1.

      ROLLBACK ENTITIES.

      io_out->write(
        'Request status verification failed.'
      ).

      RETURN.

    ENDIF.

    io_out->write(
      'RAP BUFFER STATE VERIFIED'
    ).


    "==================================================
    " STEP 05 - Verify dependent payload remains intact
    "==================================================

    READ ENTITIES OF zi_einv_rcm_req

      ENTITY RcmRequest BY \_Payload

      FIELDS ( JsonPayload )

      WITH VALUE #(
        (
          CompanyCode        = gc_bukrs
          AccountingDocument = gc_docno
          FiscalYear         = gc_year
          DocumentType       = gc_type
        )
      )

      RESULT DATA(lt_payload)
      FAILED DATA(ls_payload_failed).


    IF ls_payload_failed IS NOT INITIAL
       OR lines( lt_payload ) <> 1.

      ROLLBACK ENTITIES.

      io_out->write(
        'Dependent payload read failed.'
      ).

      RETURN.

    ENDIF.


    IF lt_payload[ 1 ]-JsonPayload <>
       ls_stage-json_payload.

      ROLLBACK ENTITIES.

      io_out->write(
        'Dependent payload mismatch.'
      ).

      RETURN.

    ENDIF.

    io_out->write(
      'DEPENDENT JSON VERIFIED'
    ).


    "==================================================
    " STEP 06 - Verify existing save guard
    "
    " Save rejection is EXPECTED for this test.
    "==================================================

    COMMIT ENTITIES IN SIMULATION MODE

      RESPONSE OF zi_einv_rcm_req

      FAILED DATA(ls_save_failed)
      REPORTED DATA(ls_save_reported).


    DATA(lv_save_subrc) = sy-subrc.

    DATA lv_guard_verified TYPE abap_bool.


    io_out->write(
      |Save Return Code: { lv_save_subrc }|
    ).


    LOOP AT ls_save_reported-rcmrequest
      INTO DATA(ls_save_msg).

      IF ls_save_msg-%msg IS BOUND.

        DATA(lv_message) =
          ls_save_msg-%msg->if_message~get_text( ).

        io_out->write( lv_message ).

        IF lv_message CS
             'Only simulation requests are permitted.'

           AND ls_save_msg-%msg->m_severity =
             if_abap_behv_message=>severity-error.

          lv_guard_verified = abap_true.

        ENDIF.

      ENDIF.

    ENDLOOP.


    DATA(lv_failed_count) =
      lines( ls_save_failed-rcmrequest ).


    "==================================================
    " STEP 07 - Clear RAP transaction
    "==================================================

    ROLLBACK ENTITIES.

    io_out->write(
      'RAP TRANSACTION CLEARED'
    ).


    IF lv_save_subrc <> 4
       OR lv_failed_count <> 1
       OR lv_guard_verified <> abap_true.

      io_out->write(
        'Simulation save guard verification failed.'
      ).

      RETURN.

    ENDIF.

    io_out->write(
      'SIMULATION RESULT SAVE BLOCKED'
    ).


    "==================================================
    " STEP 08 - Verify database state
    "==================================================

    DATA(ls_after) = get_counts( ).


    IF ls_after <> ls_before.

      io_out->write(
        'ERROR: Unexpected database records.'
      ).

      RETURN.

    ENDIF.


    io_out->write(
      'DATABASE STATE UNCHANGED'
    ).

    io_out->write(
      'TEST RESULT: PASSED'
    ).

    rv_passed = abap_true.


  ENDMETHOD.


  METHOD if_oo_adt_classrun~main.

    DATA lv_passed TYPE i.

    out->write( gc_separator ).

    out->write(
      'RCM RAP REQUEST STATE TRANSITION TEST'
    ).

    out->write(
      'SIMULATION ONLY - NO DATABASE COMMIT'
    ).

    out->write(
      'NO ACTUAL API POST'
    ).


    TRY.

        DATA(ls_before) = get_counts( ).

        IF ls_before IS NOT INITIAL.

          out->write(
            'TEST STOPPED: Existing records found.'
          ).

          RETURN.

        ENDIF.


        "==============================================
        " TEST 01 - Success response
        "==============================================

        DATA(lv_success_response) =

          `{"document_status":"SUCCESS",` &&
          `"govt_response":{"Success":"Y","Data":{` &&
          `"Irn":"` && gc_irn && `",` &&
          `"AckNo":123456789012345,` &&
          `"AckDt":"2026-12-01 15:30:00",` &&
          `"Status":"ACT",` &&
          `"SignedInvoice":"MOCK_SIGNED_INVOICE",` &&
          `"SignedQRCode":"MOCK_SIGNED_QR_CODE"` &&
          `}}}`.


        IF run_case(
             io_out       = out
             iv_http_code = 200
             iv_response  = lv_success_response
             iv_expected  = 'SIM_SUCCESS'
           ) = abap_true.

          lv_passed = lv_passed + 1.

        ENDIF.


        "==============================================
        " TEST 02 - Business rejection
        "==============================================

        DATA(lv_rejection_response) =

          `{"document_status":"FAILED",` &&
          `"govt_response":{"Success":"N"},` &&
          `"error_response":{` &&
          `"code":"VALIDATION_ERROR",` &&
          `"message":"Mock GST validation rejection"` &&
          `}}`.


        IF run_case(
             io_out       = out
             iv_http_code = 200
             iv_response  = lv_rejection_response
             iv_expected  = 'SIM_REJECTED'
           ) = abap_true.

          lv_passed = lv_passed + 1.

        ENDIF.


        "==============================================
        " TEST 03 - Connection timeout
        "==============================================

        IF run_case(
             io_out       = out
             iv_http_code = 0
             iv_response  = ``
             iv_expected  = 'SIM_UNKNOWN'
           ) = abap_true.

          lv_passed = lv_passed + 1.

        ENDIF.


        "==============================================
        " Final database verification
        "==============================================

        DATA(ls_after) = get_counts( ).

        out->write( gc_separator ).

        out->write(
          |Permanent JSON Records   : { ls_after-json_count }|
        ).

        out->write(
          |Permanent Request Records: { ls_after-request_count }|
        ).

        out->write(
          |Permanent IRN Records    : { ls_after-irn_count }|
        ).

        out->write(
          |Permanent Log Records    : { ls_after-log_count }|
        ).


        out->write( gc_separator ).

        out->write(
          'FINAL TEST SUMMARY'
        ).

        out->write(
          'Total Tests : 3'
        ).

        out->write(
          |Passed Tests: { lv_passed }|
        ).

        out->write(
          |Failed Tests: { 3 - lv_passed }|
        ).


        IF lv_passed = 3
           AND ls_after = ls_before.

          out->write(
            'FINAL TEST RESULT: SUCCESS'
          ).

        ELSE.

          out->write(
            'FINAL TEST RESULT: FAILED'
          ).

        ENDIF.


      CATCH cx_root INTO DATA(lx_error).

        ROLLBACK ENTITIES.

        out->write(
          |Technical Error: { lx_error->get_text( ) }|
        ).

        out->write(
          'FINAL TEST RESULT: FAILED'
        ).

    ENDTRY.


    out->write( gc_separator ).

    out->write(
      'No actual API POST executed.'
    ).

    out->write(
      'No actual IRN generated.'
    ).

    out->write( gc_separator ).

  ENDMETHOD.
ENDCLASS.
