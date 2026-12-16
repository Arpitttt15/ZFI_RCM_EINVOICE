
CLASS zcl_einv_rcm_pair_test DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    INTERFACES if_oo_adt_classrun.

ENDCLASS.



CLASS ZCL_EINV_RCM_PAIR_TEST IMPLEMENTATION.


  METHOD if_oo_adt_classrun~main.

    CONSTANTS:
      lc_bukrs     TYPE bukrs VALUE '1000',
      lc_docno     TYPE zei_j_1ig_docno VALUE '5100000040',
      lc_year      TYPE gjahr VALUE '2026',
      lc_type      TYPE zei_invrefnum-doc_type VALUE 'RE',

      lc_separator TYPE string
        VALUE '=================================================='.

    DATA:
      lv_json    TYPE string,
      lv_status  TYPE c LENGTH 1,
      lv_message TYPE string,
      lv_gstin   TYPE string,
      lv_passed  TYPE i,
      lv_failed  TYPE i.

    out->write( lc_separator ).
    out->write( 'RCM REQUEST AND JSON COMPOSITION TEST' ).
    out->write( 'SIMULATION ONLY - NO DATABASE COMMIT' ).
    out->write( 'NO ACTUAL API POST' ).
    out->write( lc_separator ).

    TRY.

        DATA(lo_rcm) = NEW zcl_einv_rcm( ).

        "==============================================
        " STEP 01 - Validate source document
        "==============================================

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

        IF lv_status <> zcl_einv_rcm=>gc_success
           OR ls_header-billingdocumenttype <> lc_type.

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


        lo_rcm->get_recipient_gstin(
          EXPORTING
            im_bukrs   = lc_bukrs
            im_bupla   = ls_header-businessplace
          IMPORTING
            ev_gstin   = lv_gstin
            ev_status  = lv_status
            ev_message = lv_message
        ).

        IF lv_status <> zcl_einv_rcm=>gc_success.

          out->write( lv_message ).
          RETURN.

        ENDIF.

        "==============================================
        " STEP 02 - Initial database verification
        "==============================================

        SELECT COUNT( * )
          FROM ztsd_einv_json
          WHERE bukrs    = @lc_bukrs
            AND docno    = @lc_docno
            AND doc_year = @lc_year
            AND doc_type = @lc_type
          INTO @DATA(lv_json_count).

        SELECT COUNT( * )
          FROM zteinv_rcm_req
          WHERE bukrs    = @lc_bukrs
            AND docno    = @lc_docno
            AND doc_year = @lc_year
            AND doc_type = @lc_type
          INTO @DATA(lv_req_count).

        IF lv_json_count > 0 OR lv_req_count > 0.

          out->write( 'Existing records found. Test stopped.' ).
          RETURN.

        ENDIF.


        DATA(lv_date) =
          cl_abap_context_info=>get_system_date( ).

        DATA(lv_time) =
          cl_abap_context_info=>get_system_time( ).

        DATA(lv_user) =
          cl_abap_context_info=>get_user_technical_name( ).

        "==============================================
        " STEP 03 - Execute two test cases
        "==============================================

        DO 2 TIMES.

          DATA(lv_case) = sy-index.

          out->write( lc_separator ).

          IF lv_case = 1.

            out->write( '01 - Complete request and JSON' ).

          ELSE.

            out->write( '02 - Request without JSON' ).

          ENDIF.


          "--------------------------------------------
          " Create root processing request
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
                %cid = 'REQ_001'

                companycode        = lc_bukrs
                accountingdocument = lc_docno
                fiscalyear         = lc_year
                documenttype       = lc_type

                businessplace =
                  ls_header-businessplace

                recipientgstin = lv_gstin

                selfinvoicenumber =
                  '5100000040100026'

                selfinvoicedate =
                  ls_header-postingdate

                processingmode = 'T'
                requeststatus  = 'SIMULATED'
                attemptcount   = 0

                createdby    = lv_user
                creationdate = lv_date
                creationtime = lv_time
                changeddate  = lv_date
                changedtime  = lv_time
              )
            )

            MAPPED DATA(ls_mapped)
            FAILED DATA(ls_failed)
            REPORTED DATA(ls_reported).


          IF ls_failed-rcmrequest IS NOT INITIAL
             OR lines( ls_mapped-rcmrequest ) <> 1.

            ROLLBACK ENTITIES.

            out->write( 'Root request creation failed.' ).
            out->write( 'FINAL TEST RESULT: FAILED' ).
            RETURN.

          ENDIF.

          out->write( 'Root request created.' ).


          "--------------------------------------------
          " Create dependent JSON for positive test
          "--------------------------------------------

          IF lv_case = 1.

            MODIFY ENTITIES OF zi_einv_rcm_req

              ENTITY rcmrequest

              CREATE BY \_payload

              FIELDS (
                creationdate
                creationtime
                jsonpayload
              )

              WITH VALUE #(
                (
                  companycode        = lc_bukrs
                  accountingdocument = lc_docno
                  fiscalyear         = lc_year
                  documenttype       = lc_type

                  %target = VALUE #(
                    (
                      %cid = 'PAYLOAD_001'

                      creationdate = lv_date
                      creationtime = lv_time
                      jsonpayload  = lv_json
                    )
                  )
                )
              )

              MAPPED DATA(ls_payload_mapped)
              FAILED DATA(ls_payload_failed)
              REPORTED DATA(ls_payload_reported).


            IF ls_payload_failed IS NOT INITIAL
               OR lines(
                    ls_payload_mapped-requestpayload ) <> 1.

              ROLLBACK ENTITIES.

              out->write( 'Child JSON creation failed.' ).
              out->write( 'FINAL TEST RESULT: FAILED' ).
              RETURN.

            ENDIF.

            out->write( 'Dependent JSON created.' ).


            "Verify exact payload content

            READ ENTITIES OF zi_einv_rcm_req

              ENTITY rcmrequest BY \_payload

              FIELDS ( jsonpayload )

              WITH VALUE #(
                (
                  companycode        = lc_bukrs
                  accountingdocument = lc_docno
                  fiscalyear         = lc_year
                  documenttype       = lc_type
                )
              )

              RESULT DATA(lt_payload)

              FAILED DATA(ls_read_failed).


            IF ls_read_failed IS NOT INITIAL
               OR lines( lt_payload ) <> 1.

              ROLLBACK ENTITIES.

              out->write( 'Dependent JSON read failed.' ).
              RETURN.

            ENDIF.


            IF lt_payload[ 1 ]-jsonpayload <> lv_json.

              ROLLBACK ENTITIES.

              out->write( 'JSON content mismatch.' ).
              RETURN.

            ENDIF.

            out->write( 'JSON buffer content matched.' ).

          ELSE.

            out->write( 'JSON child intentionally omitted.' ).

          ENDIF.


          "--------------------------------------------
          " Execute RAP save simulation
          "--------------------------------------------

          COMMIT ENTITIES IN SIMULATION MODE

            RESPONSE OF zi_einv_rcm_req

            FAILED DATA(ls_save_failed)

            REPORTED DATA(ls_save_reported).

          DATA(lv_save_subrc) = sy-subrc.

          DATA(lv_pair_error) = abap_false.
          DATA(lv_test_ok) = abap_false.


          out->write(
            |Save Return Code: { lv_save_subrc }|
          ).

          LOOP AT ls_save_reported-rcmrequest
            INTO DATA(ls_report).

            IF ls_report-%msg IS BOUND.

              DATA(lv_text) =
                ls_report-%msg->if_message~get_text( ).

              out->write( lv_text ).

              IF lv_text CS
                   'Request requires exactly one JSON payload'

                 AND ls_report-%msg->m_severity =
                     if_abap_behv_message=>severity-error.

                lv_pair_error = abap_true.

              ENDIF.

            ENDIF.

          ENDLOOP.


          "--------------------------------------------
          " Validate expected result
          "--------------------------------------------

          IF lv_case = 1.

            lv_test_ok = xsdbool(
              lv_save_subrc = 0
              AND ls_save_failed IS INITIAL
            ).

          ELSE.

            lv_test_ok = xsdbool(
              lv_save_subrc = 4
              AND ls_save_failed-rcmrequest
                    IS NOT INITIAL
              AND lv_pair_error = abap_true
            ).

          ENDIF.


          "--------------------------------------------
          " Always rollback RAP transaction
          "--------------------------------------------

          ROLLBACK ENTITIES.


          SELECT COUNT( * )
            FROM ztsd_einv_json
            WHERE bukrs    = @lc_bukrs
              AND docno    = @lc_docno
              AND doc_year = @lc_year
              AND doc_type = @lc_type
            INTO @lv_json_count.

          SELECT COUNT( * )
            FROM zteinv_rcm_req
            WHERE bukrs    = @lc_bukrs
              AND docno    = @lc_docno
              AND doc_year = @lc_year
              AND doc_type = @lc_type
            INTO @lv_req_count.


          IF lv_json_count <> 0 OR lv_req_count <> 0.

            out->write( 'Unexpected permanent records.' ).
            out->write( 'FINAL TEST RESULT: FAILED' ).
            RETURN.

          ENDIF.

          out->write( 'No permanent database records.' ).


          IF lv_test_ok = abap_true.

            lv_passed = lv_passed + 1.
            out->write( 'TEST RESULT: PASSED' ).

          ELSE.

            lv_failed = lv_failed + 1.
            out->write( 'TEST RESULT: FAILED' ).

          ENDIF.

        ENDDO.


        out->write( lc_separator ).
        out->write( 'FINAL TEST SUMMARY' ).

        out->write( 'Total Tests  : 2' ).
        out->write( |Passed Tests : { lv_passed }| ).
        out->write( |Failed Tests : { lv_failed }| ).

        IF lv_passed = 2 AND lv_failed = 0.

          out->write( 'FINAL TEST RESULT: SUCCESS' ).

        ELSE.

          out->write( 'FINAL TEST RESULT: FAILED' ).

        ENDIF.

      CATCH cx_root INTO DATA(lx_error).

        ROLLBACK ENTITIES.

        out->write(
          |Technical Error: { lx_error->get_text( ) }|
        ).

        out->write( 'FINAL TEST RESULT: FAILED' ).

    ENDTRY.

    out->write( lc_separator ).
    out->write( 'No actual API POST executed.' ).
    out->write( 'No actual IRN generated.' ).
    out->write( lc_separator ).

  ENDMETHOD.
ENDCLASS.
