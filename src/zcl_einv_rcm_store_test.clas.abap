
CLASS zcl_einv_rcm_store_test DEFINITION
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

      gc_separator TYPE string
        VALUE '=================================================='.

ENDCLASS.



CLASS ZCL_EINV_RCM_STORE_TEST IMPLEMENTATION.


  METHOD if_oo_adt_classrun~main.

    DATA lv_guard_verified TYPE abap_bool.

    out->write( gc_separator ).

    out->write(
      'RCM LEGACY JSON WRITE RESTRICTION TEST'
    ).

    out->write(
      'SIMULATION ONLY - NO DATABASE COMMIT'
    ).

    out->write(
      'NO ACTUAL API POST'
    ).

    out->write( gc_separator ).


    TRY.

        "==============================================
        " STEP 01 - Verify initial database state
        "==============================================

        SELECT COUNT( * )

          FROM ztsd_einv_json

          WHERE bukrs    = @gc_bukrs
            AND docno    = @gc_docno
            AND doc_year = @gc_year
            AND doc_type = @gc_type

          INTO @DATA(lv_json_before).


        SELECT COUNT( * )

          FROM zteinv_rcm_req

          WHERE bukrs    = @gc_bukrs
            AND docno    = @gc_docno
            AND doc_year = @gc_year
            AND doc_type = @gc_type

          INTO @DATA(lv_req_before).


        IF lv_json_before <> 0
           OR lv_req_before <> 0.

          out->write(
            'TEST STOPPED: Existing records found.'
          ).

          RETURN.

        ENDIF.


        out->write(
          'STEP 01 - INITIAL DATABASE STATE VALID'
        ).


        "==============================================
        " STEP 02 - Attempt obsolete independent CREATE
        "==============================================

        DATA(lv_date) =
          cl_abap_context_info=>get_system_date( ).

        DATA(lv_time) =
          cl_abap_context_info=>get_system_time( ).


        MODIFY ENTITIES OF zi_einv_rcm_store

          ENTITY JsonStore

          CREATE FIELDS (

            CompanyCode
            AccountingDocument
            FiscalYear
            DocumentType
            CreationDate
            CreationTime
            JsonPayload

          )

          WITH VALUE #(
            (
              %cid = 'LEGACY_TEST_001'

              CompanyCode        = gc_bukrs
              AccountingDocument = gc_docno
              FiscalYear         = gc_year
              DocumentType       = gc_type

              CreationDate = lv_date
              CreationTime = lv_time

              JsonPayload = '{"simulation":true}'
            )
          )

          MAPPED DATA(ls_mapped)
          FAILED DATA(ls_failed)
          REPORTED DATA(ls_reported).


        out->write(
          |Mapped Count: { lines( ls_mapped-jsonstore ) }|
        ).

        out->write(
          |Failed Count: { lines( ls_failed-jsonstore ) }|
        ).


        "==============================================
        " STEP 03 - Verify expected rejection message
        "==============================================

        LOOP AT ls_reported-jsonstore
          INTO DATA(ls_message).

          IF ls_message-%msg IS BOUND.

            DATA(lv_message) =
              ls_message-%msg->if_message~get_text( ).

            out->write(
              |Message: { lv_message }|
            ).


            IF lv_message CS
                 'Independent JSON creation is disabled.'

               AND ls_message-%msg->m_severity =
                   if_abap_behv_message=>severity-error.

              lv_guard_verified = abap_true.

            ENDIF.

          ENDIF.

        ENDLOOP.


        DATA(lv_failed_count) =
          lines( ls_failed-jsonstore ).

        DATA(lv_mapped_count) =
          lines( ls_mapped-jsonstore ).


        "==============================================
        " STEP 04 - Always clear RAP transaction
        "==============================================

        ROLLBACK ENTITIES.


        IF lv_failed_count <> 1
           OR lv_mapped_count <> 0
           OR lv_guard_verified <> abap_true.

          out->write(
            'ERROR: Legacy write restriction failed.'
          ).

          out->write(
            'FINAL TEST RESULT: FAILED'
          ).

          RETURN.

        ENDIF.


        out->write(
          'STEP 02 - INDEPENDENT CREATE BLOCKED'
        ).

        out->write(
          'STEP 03 - REJECTION MESSAGE VERIFIED'
        ).

        out->write(
          'STEP 04 - RAP TRANSACTION CLEARED'
        ).


        "==============================================
        " STEP 05 - Verify unchanged database state
        "==============================================

        SELECT COUNT( * )

          FROM ztsd_einv_json

          WHERE bukrs    = @gc_bukrs
            AND docno    = @gc_docno
            AND doc_year = @gc_year
            AND doc_type = @gc_type

          INTO @DATA(lv_json_after).


        SELECT COUNT( * )

          FROM zteinv_rcm_req

          WHERE bukrs    = @gc_bukrs
            AND docno    = @gc_docno
            AND doc_year = @gc_year
            AND doc_type = @gc_type

          INTO @DATA(lv_req_after).


        out->write(
          |Permanent JSON Records   : { lv_json_after }|
        ).

        out->write(
          |Permanent Request Records: { lv_req_after }|
        ).


        IF lv_json_after = lv_json_before
           AND lv_req_after = lv_req_before.

          out->write(
            'STEP 05 - DATABASE STATE UNCHANGED'
          ).

          out->write(
            'FINAL TEST RESULT: SUCCESS'
          ).

        ELSE.

          out->write(
            'ERROR: Unexpected database records.'
          ).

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
