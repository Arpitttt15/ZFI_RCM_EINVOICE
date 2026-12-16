
CLASS zcl_einv_rcm_req_guard_test DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    INTERFACES if_oo_adt_classrun.

  PRIVATE SECTION.

    TYPES:
      BEGIN OF ty_case,
        test_name     TYPE string,
        proc_mode     TYPE c LENGTH 1,
        req_status    TYPE c LENGTH 12,
        attempt_count TYPE i,
        expected_ok   TYPE abap_bool,
      END OF ty_case,

      ty_cases TYPE STANDARD TABLE OF ty_case
        WITH EMPTY KEY.

ENDCLASS.



CLASS ZCL_EINV_RCM_REQ_GUARD_TEST IMPLEMENTATION.


  METHOD if_oo_adt_classrun~main.

    CONSTANTS:
      lc_bukrs     TYPE bukrs VALUE '1000',
      lc_docno     TYPE zei_j_1ig_docno VALUE '5100000040',
      lc_year      TYPE gjahr VALUE '2026',
      lc_separator TYPE string
        VALUE '=================================================='.

    DATA:
      lv_json    TYPE string,
      lv_status  TYPE c LENGTH 1,
      lv_message TYPE string,
      lv_passed  TYPE i,
      lv_failed  TYPE i.

    DATA(lt_cases) = VALUE ty_cases(

      ( test_name = '01 - Valid simulation request'
        proc_mode = 'T'
        req_status = 'SIMULATED'
        attempt_count = 0
        expected_ok = abap_true )

      ( test_name = '02 - Productive mode rejected'
        proc_mode = 'P'
        req_status = 'SIMULATED'
        attempt_count = 0
        expected_ok = abap_false )

      ( test_name = '03 - Queued status rejected'
        proc_mode = 'T'
        req_status = 'QUEUED'
        attempt_count = 0
        expected_ok = abap_false )

      ( test_name = '04 - Attempt count rejected'
        proc_mode = 'T'
        req_status = 'SIMULATED'
        attempt_count = 1
        expected_ok = abap_false )

    ).

    out->write( lc_separator ).
    out->write( 'RCM REQUEST SAFETY VALIDATION TEST' ).
    out->write( 'SIMULATION ONLY - NO DATABASE COMMIT' ).
    out->write( 'NO ACTUAL API POST' ).
    out->write( lc_separator ).

    TRY.

        "==============================================
        " Prepare validated source document
        "==============================================

        DATA(lo_rcm) = NEW zcl_einv_rcm( ).

        lo_rcm->get_document_data(
          EXPORTING
            im_bukrs   = lc_bukrs
            im_docno   = lc_docno
            im_year    = lc_year
          IMPORTING
            es_header  = DATA(ls_header)
            ev_status  = lv_status
            ev_message = lv_message
        ).

        IF lv_status <> zcl_einv_rcm=>gc_success.
          out->write( lv_message ).
          RETURN.
        ENDIF.

        lo_rcm->create_full_json_preview(
          EXPORTING
            im_bukrs   = lc_bukrs
            im_docno   = lc_docno
            im_year    = lc_year
          IMPORTING
            ev_json    = lv_json
            ev_status  = lv_status
            ev_message = lv_message
        ).

        IF lv_status <> zcl_einv_rcm=>gc_success
           OR lv_json IS INITIAL.

          out->write( lv_message ).
          RETURN.

        ENDIF.

        "==============================================
        " Ensure no existing database records
        "==============================================

        SELECT COUNT( * )
          FROM ztsd_einv_json
          WHERE bukrs    = @lc_bukrs
            AND docno    = @lc_docno
            AND doc_year = @lc_year
            AND doc_type = @ls_header-billingdocumenttype
          INTO @DATA(lv_json_count).

        SELECT COUNT( * )
          FROM zteinv_rcm_req
          WHERE bukrs    = @lc_bukrs
            AND docno    = @lc_docno
            AND doc_year = @lc_year
            AND doc_type = @ls_header-billingdocumenttype
          INTO @DATA(lv_req_count).

        IF lv_json_count > 0 OR lv_req_count > 0.

          out->write(
            'TEST STOPPED: Existing records found.'
          ).

          RETURN.

        ENDIF.

        DATA(lv_date) =
          cl_abap_context_info=>get_system_date( ).

        DATA(lv_time) =
          cl_abap_context_info=>get_system_time( ).

        DATA(lv_user) =
          cl_abap_context_info=>get_user_technical_name( ).

        "==============================================
        " Execute positive and negative test cases
        "==============================================

        LOOP AT lt_cases INTO DATA(ls_case).

          out->write( lc_separator ).
          out->write( ls_case-test_name ).

          out->write(
            |Processing Mode: { ls_case-proc_mode }|
          ).

          out->write(
            |Request Status : { ls_case-req_status }|
          ).

          out->write(
            |Attempt Count  : { ls_case-attempt_count }|
          ).

          "--------------------------------------------
          " Create JSON transactional buffer
          "--------------------------------------------

          MODIFY ENTITIES OF zi_einv_rcm_store

            ENTITY jsonstore

            CREATE FIELDS (
              companycode
              accountingdocument
              fiscalyear
              documenttype
              creationdate
              creationtime
              jsonpayload
            )

            WITH VALUE #(
              (
                %cid = 'JSON_001'

                companycode        = lc_bukrs
                accountingdocument = lc_docno
                fiscalyear         = lc_year

                documenttype =
                  ls_header-billingdocumenttype

                creationdate = lv_date
                creationtime = lv_time
                jsonpayload  = lv_json
              )
            )

            MAPPED DATA(ls_json_mapped)
            FAILED DATA(ls_json_failed)
            REPORTED DATA(ls_json_reported).

          IF ls_json_failed-jsonstore IS NOT INITIAL
             OR lines( ls_json_mapped-jsonstore ) <> 1.

            ROLLBACK ENTITIES.

            out->write( 'JSON buffer creation failed.' ).
            out->write( 'FINAL TEST RESULT: FAILED' ).

            RETURN.

          ENDIF.

          "--------------------------------------------
          " Create processing request
          "--------------------------------------------

          MODIFY ENTITIES OF zi_einv_rcm_req

            ENTITY rcmrequest

            CREATE FIELDS (
              companycode
              accountingdocument
              fiscalyear
              documenttype
              businessplace
              recipientgstin
              selfinvoicenumber
              selfinvoicedate
              processingmode
              requeststatus
              attemptcount
              createdby
              creationdate
              creationtime
              changeddate
              changedtime
            )

            WITH VALUE #(
              (
                %cid = 'REQUEST_001'

                companycode        = lc_bukrs
                accountingdocument = lc_docno
                fiscalyear         = lc_year

                documenttype =
                  ls_header-billingdocumenttype

                businessplace =
                  ls_header-businessplace

                recipientgstin = '27AACCM1261A1Z3'

                selfinvoicenumber =
                  '5100000040100026'

                selfinvoicedate =
                  ls_header-postingdate

                processingmode =
                  ls_case-proc_mode

                requeststatus =
                  ls_case-req_status

                attemptcount =
                  ls_case-attempt_count

                createdby    = lv_user
                creationdate = lv_date
                creationtime = lv_time
                changeddate  = lv_date
                changedtime  = lv_time
              )
            )

            MAPPED DATA(ls_req_mapped)
            FAILED DATA(ls_req_failed)
            REPORTED DATA(ls_req_reported).

          IF ls_req_failed-rcmrequest IS NOT INITIAL
             OR lines( ls_req_mapped-rcmrequest ) <> 1.

            ROLLBACK ENTITIES.

            out->write( 'Request buffer creation failed.' ).
            out->write( 'FINAL TEST RESULT: FAILED' ).

            RETURN.

          ENDIF.

          "--------------------------------------------
          " Trigger combined save validation
          "--------------------------------------------

          COMMIT ENTITIES IN SIMULATION MODE

            RESPONSE OF zi_einv_rcm_store
            FAILED DATA(ls_json_save_failed)
            REPORTED DATA(ls_json_save_reported)

            RESPONSE OF zi_einv_rcm_req
            FAILED DATA(ls_req_save_failed)
            REPORTED DATA(ls_req_save_reported).

          DATA(lv_commit_subrc) = sy-subrc.

          DATA(lv_guard_message) = abap_false.
          DATA(lv_test_ok) = abap_false.

          out->write(
            |Save Return Code: { lv_commit_subrc }|
          ).

          out->write(
            |Failed Requests: { lines(
              ls_req_save_failed-rcmrequest ) }|
          ).

          LOOP AT ls_req_save_reported-rcmrequest
            INTO DATA(ls_report).

            IF ls_report-%msg IS BOUND.

              DATA(lv_text) =
                ls_report-%msg->if_message~get_text( ).

              out->write( lv_text ).

              IF lv_text CS
                   'Only simulation requests are permitted'

                 AND ls_report-%msg->m_severity =
                   if_abap_behv_message=>severity-error.

                lv_guard_message = abap_true.

              ENDIF.

            ENDIF.

          ENDLOOP.

          "--------------------------------------------
          " Verify positive or negative result
          "--------------------------------------------

          IF ls_case-expected_ok = abap_true.

            lv_test_ok = xsdbool(
              lv_commit_subrc = 0
              AND ls_req_save_failed-rcmrequest
                    IS INITIAL
              AND ls_json_save_failed-jsonstore
                    IS INITIAL
            ).

          ELSE.

            lv_test_ok = xsdbool(
              lv_commit_subrc = 4
              AND ls_req_save_failed-rcmrequest
                    IS NOT INITIAL
              AND lv_guard_message = abap_true
            ).

          ENDIF.

          "--------------------------------------------
          " Always clear both RAP transactional buffers
          "--------------------------------------------

          ROLLBACK ENTITIES.

          "--------------------------------------------
          " Verify no permanent records
          "--------------------------------------------

          SELECT COUNT( * )
            FROM ztsd_einv_json
            WHERE bukrs    = @lc_bukrs
              AND docno    = @lc_docno
              AND doc_year = @lc_year
              AND doc_type =
                @ls_header-billingdocumenttype
            INTO @lv_json_count.

          SELECT COUNT( * )
            FROM zteinv_rcm_req
            WHERE bukrs    = @lc_bukrs
              AND docno    = @lc_docno
              AND doc_year = @lc_year
              AND doc_type =
                @ls_header-billingdocumenttype
            INTO @lv_req_count.

          IF lv_json_count > 0 OR lv_req_count > 0.

            out->write(
              'ERROR: Unexpected permanent records.'
            ).

            out->write( 'FINAL TEST RESULT: FAILED' ).

            RETURN.

          ENDIF.

          out->write(
            'No permanent database records.'
          ).

          IF lv_test_ok = abap_true.

            lv_passed = lv_passed + 1.
            out->write( 'TEST RESULT: PASSED' ).

          ELSE.

            lv_failed = lv_failed + 1.
            out->write( 'TEST RESULT: FAILED' ).

          ENDIF.

        ENDLOOP.

        "==============================================
        " Final summary
        "==============================================

        out->write( lc_separator ).
        out->write( 'FINAL TEST SUMMARY' ).

        out->write(
          |Total Tests  : { lines( lt_cases ) }|
        ).

        out->write( |Passed Tests : { lv_passed }| ).
        out->write( |Failed Tests : { lv_failed }| ).

        IF lv_failed = 0 AND lv_passed = lines( lt_cases ).

          out->write( 'FINAL TEST RESULT: SUCCESS' ).

        ELSE.

          out->write( 'FINAL TEST RESULT: FAILED' ).

        ENDIF.

        out->write( lc_separator ).
        out->write( 'No actual API POST executed.' ).
        out->write( 'No actual IRN generated.' ).
        out->write( 'No permanent database records.' ).

      CATCH cx_root INTO DATA(lx_error).

        ROLLBACK ENTITIES.

        out->write(
          |Technical Error: { lx_error->get_text( ) }|
        ).

        out->write( 'FINAL TEST RESULT: FAILED' ).

    ENDTRY.

    out->write( lc_separator ).

  ENDMETHOD.
ENDCLASS.
