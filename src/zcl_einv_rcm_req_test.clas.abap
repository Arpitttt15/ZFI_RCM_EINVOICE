CLASS zcl_einv_rcm_req_test DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.

    INTERFACES if_oo_adt_classrun.

  PRIVATE SECTION.

    TYPES:

      BEGIN OF ty_docdtls,
        typ TYPE string,
        no  TYPE string,
        dt  TYPE string,
      END OF ty_docdtls,

      BEGIN OF ty_buyerdtls,
        gstin TYPE string,
      END OF ty_buyerdtls,

      BEGIN OF ty_trandtls,
        suptyp TYPE string,
      END OF ty_trandtls,

      BEGIN OF ty_payload_header,
        docdtls   TYPE ty_docdtls,
        buyerdtls TYPE ty_buyerdtls,
        trandtls  TYPE ty_trandtls,
      END OF ty_payload_header.

ENDCLASS.



CLASS ZCL_EINV_RCM_REQ_TEST IMPLEMENTATION.


  METHOD if_oo_adt_classrun~main.


    CONSTANTS:

      lc_bukrs     TYPE bukrs
        VALUE '1000',

      lc_docno     TYPE zei_j_1ig_docno
        VALUE '5100000040',

      lc_year      TYPE gjahr
        VALUE '2026',

      lc_separator TYPE string
        VALUE '=================================================='.


    DATA:

      lv_json    TYPE string,
      lv_status  TYPE c LENGTH 1,
      lv_message TYPE string,
      lv_stage   TYPE string,
      ls_payload TYPE ty_payload_header.


    out->write( lc_separator ).

    out->write(
      'RCM E-INVOICE - PROCESSING REQUEST TEST'
    ).

    out->write(
      'SIMULATION MODE - NO PERMANENT DATABASE WRITE'
    ).

    out->write(
      'NO ACTUAL API POST'
    ).

    out->write( lc_separator ).


    TRY.


        DATA(lo_rcm) = NEW zcl_einv_rcm( ).


        "==============================================
        " STEP 01 - Validate accounting document
        "==============================================

        lv_stage = 'DOCUMENT VALIDATION'.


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


        out->write(
          'STEP 01 - DOCUMENT VALIDATED'
        ).


        "==============================================
        " STEP 02 - Generate complete RCM JSON
        "==============================================

        lv_stage = 'JSON GENERATION'.

        CLEAR:
          lv_status,
          lv_message.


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

          out->write(
            |JSON generation failed: { lv_message }|
          ).

          RETURN.

        ENDIF.


        out->write(
          'STEP 02 - JSON GENERATED'
        ).

        out->write(
          |JSON Length: { strlen( lv_json ) }|
        ).


        "==============================================
        " STEP 03 - Extract actual payload header
        "==============================================

        lv_stage = 'PAYLOAD HEADER VALIDATION'.


        /ui2/cl_json=>deserialize(
          EXPORTING
            json = lv_json
          CHANGING
            data = ls_payload
        ).


        IF ls_payload-docdtls-no IS INITIAL

           OR strlen( ls_payload-docdtls-no ) > 16

           OR strlen( ls_payload-buyerdtls-gstin ) <> 15

           OR ls_payload-docdtls-typ <> 'INV'

           OR ls_payload-trandtls-suptyp <> 'RCMDOM'.


          out->write(
            'Invalid RCM JSON header.'
          ).

          RETURN.


        ENDIF.


        out->write(
          'STEP 03 - PAYLOAD HEADER VALIDATED'
        ).

        out->write(
          |Company Code: { ls_header-companycode }|
        ).

        out->write(
          |Document No.: { ls_header-billingdocument }|
        ).

        out->write(
          |Fiscal Year : { ls_header-fiscalyear }|
        ).

        out->write(
          |Document Type: { ls_header-billingdocumenttype }|
        ).

        out->write(
          |Business Place: { ls_header-businessplace }|
        ).

        out->write(
          |Self-Invoice No.: { ls_payload-docdtls-no }|
        ).

        out->write(
          |Recipient GSTIN: { ls_payload-buyerdtls-gstin }|
        ).


        "==============================================
        " STEP 04 - Existing JSON and request check
        "==============================================

        lv_stage = 'DUPLICATE CHECK'.


        SELECT SINGLE docno

          FROM ztsd_einv_json

          WHERE bukrs    = @lc_bukrs
            AND docno    = @lc_docno
            AND doc_year = @lc_year
            AND doc_type =
              @ls_header-billingdocumenttype

          INTO @DATA(lv_existing_json).


        IF sy-subrc = 0.

          out->write(
            'TEST STOPPED: JSON record already exists.'
          ).

          RETURN.

        ENDIF.


        SELECT SINGLE docno

          FROM zteinv_rcm_req

          WHERE bukrs    = @lc_bukrs
            AND docno    = @lc_docno
            AND doc_year = @lc_year
            AND doc_type =
              @ls_header-billingdocumenttype

          INTO @DATA(lv_existing_request).


        IF sy-subrc = 0.

          out->write(
            'TEST STOPPED: Processing request exists.'
          ).

          RETURN.

        ENDIF.


        out->write(
          'STEP 04 - NO EXISTING JSON OR REQUEST'
        ).


        DATA(lv_date) =
          cl_abap_context_info=>get_system_date( ).

        DATA(lv_time) =
          cl_abap_context_info=>get_system_time( ).

        DATA(lv_user) =
          cl_abap_context_info=>get_user_technical_name( ).


        "==============================================
        " STEP 05 - Create JSON in RAP buffer
        "==============================================

        lv_stage = 'JSON RAP CREATE'.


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

              companycode     = lc_bukrs
              accountingdocument = lc_docno
              fiscalyear      = lc_year

              documenttype =
                ls_header-billingdocumenttype

              creationdate = lv_date
              creationtime = lv_time

              jsonpayload = lv_json
            )

          )

          MAPPED DATA(ls_json_mapped)

          FAILED DATA(ls_json_failed)

          REPORTED DATA(ls_json_reported).


        IF ls_json_failed-jsonstore IS NOT INITIAL

           OR lines( ls_json_mapped-jsonstore ) <> 1.


          LOOP AT ls_json_reported-jsonstore
            INTO DATA(ls_json_msg).

            IF ls_json_msg-%msg IS BOUND.

              out->write(
                ls_json_msg-%msg->if_message~get_text( )
              ).

            ENDIF.

          ENDLOOP.


          ROLLBACK ENTITIES.

          out->write(
            'STEP 05 - JSON RAP CREATE FAILED'
          ).

          RETURN.


        ENDIF.


        out->write(
          'STEP 05 - JSON CREATED IN RAP BUFFER'
        ).


        "==============================================
        " STEP 06 - Create processing request
        "==============================================

        lv_stage = 'REQUEST RAP CREATE'.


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

              recipientgstin =
                ls_payload-buyerdtls-gstin

              selfinvoicenumber =
                ls_payload-docdtls-no

              selfinvoicedate =
                ls_header-postingdate

              processingmode = 'T'

              requeststatus = 'SIMULATED'

              attemptcount = 0

              createdby    = lv_user
              creationdate = lv_date
              creationtime = lv_time

              changeddate = lv_date
              changedtime = lv_time
            )

          )

          MAPPED DATA(ls_req_mapped)

          FAILED DATA(ls_req_failed)

          REPORTED DATA(ls_req_reported).


        IF ls_req_failed-rcmrequest IS NOT INITIAL

           OR lines( ls_req_mapped-rcmrequest ) <> 1.


          LOOP AT ls_req_reported-rcmrequest
            INTO DATA(ls_req_msg).

            IF ls_req_msg-%msg IS BOUND.

              out->write(
                ls_req_msg-%msg->if_message~get_text( )
              ).

            ENDIF.

          ENDLOOP.


          ROLLBACK ENTITIES.

          out->write(
            'STEP 06 - REQUEST RAP CREATE FAILED'
          ).

          RETURN.


        ENDIF.


        out->write(
          'STEP 06 - REQUEST CREATED IN RAP BUFFER'
        ).


        "==============================================
        " STEP 07 - Verify JSON buffer
        "==============================================

        lv_stage = 'JSON BUFFER VALIDATION'.


        READ ENTITIES OF zi_einv_rcm_store

          ENTITY jsonstore

          ALL FIELDS

          WITH VALUE #(

            (
              companycode        = lc_bukrs
              accountingdocument = lc_docno
              fiscalyear         = lc_year

              documenttype =
                ls_header-billingdocumenttype
            )

          )

          RESULT DATA(lt_json_read)

          FAILED DATA(ls_json_read_failed).


        IF lines( lt_json_read ) <> 1

           OR ls_json_read_failed-jsonstore
              IS NOT INITIAL.


          ROLLBACK ENTITIES.

          out->write(
            'STEP 07 - JSON BUFFER READ FAILED'
          ).

          RETURN.


        ENDIF.


        IF lt_json_read[ 1 ]-jsonpayload <> lv_json.

          ROLLBACK ENTITIES.

          out->write(
            'STEP 07 - JSON CONTENT MISMATCH'
          ).

          RETURN.

        ENDIF.


        out->write(
          'STEP 07 - JSON BUFFER CONTENT MATCHED'
        ).


        "==============================================
        " STEP 08 - Verify request buffer
        "==============================================

        lv_stage = 'REQUEST BUFFER VALIDATION'.


        READ ENTITIES OF zi_einv_rcm_req

          ENTITY rcmrequest

          ALL FIELDS

          WITH VALUE #(

            (
              companycode        = lc_bukrs
              accountingdocument = lc_docno
              fiscalyear         = lc_year

              documenttype =
                ls_header-billingdocumenttype
            )

          )

          RESULT DATA(lt_req_read)

          FAILED DATA(ls_req_read_failed).


        IF lines( lt_req_read ) <> 1

           OR ls_req_read_failed-rcmrequest
              IS NOT INITIAL.


          ROLLBACK ENTITIES.

          out->write(
            'STEP 08 - REQUEST BUFFER READ FAILED'
          ).

          RETURN.


        ENDIF.


        DATA(ls_req_read) = lt_req_read[ 1 ].


        IF ls_req_read-processingmode <> 'T'

           OR ls_req_read-requeststatus <> 'SIMULATED'

           OR ls_req_read-selfinvoicenumber <>
              ls_payload-docdtls-no

           OR ls_req_read-recipientgstin <>
              ls_payload-buyerdtls-gstin

           OR ls_req_read-attemptcount <> 0.


          ROLLBACK ENTITIES.

          out->write(
            'STEP 08 - REQUEST BUFFER CONTENT MISMATCH'
          ).

          RETURN.


        ENDIF.


        out->write(
          'STEP 08 - REQUEST BUFFER CONTENT MATCHED'
        ).

        out->write(
          |Processing Mode: { ls_req_read-processingmode }|
        ).

        out->write(
          |Request Status : { ls_req_read-requeststatus }|
        ).

        out->write(
          |Attempt Count  : { ls_req_read-attemptcount }|
        ).


        "==============================================
        " STEP 09 - Simulate combined RAP save
        "==============================================

        lv_stage = 'COMBINED SAVE SIMULATION'.


        COMMIT ENTITIES IN SIMULATION MODE

          RESPONSE OF zi_einv_rcm_store

          FAILED DATA(ls_json_save_failed)

          REPORTED DATA(ls_json_save_reported)

          RESPONSE OF zi_einv_rcm_req

          FAILED DATA(ls_req_save_failed)

          REPORTED DATA(ls_req_save_reported).


        DATA(lv_commit_subrc) = sy-subrc.


        LOOP AT ls_json_save_reported-jsonstore
          INTO DATA(ls_json_save_msg).

          IF ls_json_save_msg-%msg IS BOUND.

            out->write(
              ls_json_save_msg-%msg->if_message~get_text( )
            ).

          ENDIF.

        ENDLOOP.


        LOOP AT ls_req_save_reported-rcmrequest
          INTO DATA(ls_req_save_msg).

          IF ls_req_save_msg-%msg IS BOUND.

            out->write(
              ls_req_save_msg-%msg->if_message~get_text( )
            ).

          ENDIF.

        ENDLOOP.


        IF lv_commit_subrc <> 0

           OR ls_json_save_failed-jsonstore
              IS NOT INITIAL

           OR ls_req_save_failed-rcmrequest
              IS NOT INITIAL.


          ROLLBACK ENTITIES.

          out->write(
            'STEP 09 - COMBINED SAVE SIMULATION FAILED'
          ).

          RETURN.


        ENDIF.


        out->write(
          'STEP 09 - COMBINED SAVE SIMULATION SUCCESSFUL'
        ).


        "==============================================
        " STEP 10 - Clear RAP transaction
        "==============================================

        ROLLBACK ENTITIES.


        out->write(
          'STEP 10 - RAP TRANSACTION CLEARED'
        ).


        "==============================================
        " STEP 11 - Verify no permanent database write
        "==============================================

        lv_stage = 'POST ROLLBACK VERIFICATION'.


        SELECT SINGLE docno

          FROM ztsd_einv_json

          WHERE bukrs    = @lc_bukrs
            AND docno    = @lc_docno
            AND doc_year = @lc_year
            AND doc_type =
              @ls_header-billingdocumenttype

          INTO @DATA(lv_saved_json).


        DATA(lv_json_subrc) = sy-subrc.


        SELECT SINGLE docno

          FROM zteinv_rcm_req

          WHERE bukrs    = @lc_bukrs
            AND docno    = @lc_docno
            AND doc_year = @lc_year
            AND doc_type =
              @ls_header-billingdocumenttype

          INTO @DATA(lv_saved_req).


        DATA(lv_req_subrc) = sy-subrc.


        IF lv_json_subrc = 4
           AND lv_req_subrc = 4.


          out->write(
            'STEP 11 - NO PERMANENT DATABASE RECORDS'
          ).

          out->write(
            'FINAL TEST RESULT: SUCCESS'
          ).


        ELSE.


          out->write(
            'FINAL TEST RESULT: FAILED - REVIEW REQUIRED'
          ).


        ENDIF.


        out->write( lc_separator ).

        out->write(
          'No actual API POST executed.'
        ).

        out->write(
          'No actual IRN generated.'
        ).


      CATCH cx_root INTO DATA(lx_error).


        ROLLBACK ENTITIES.


        out->write(
          |Failed Stage: { lv_stage }|
        ).

        out->write(
          |Technical Error: { lx_error->get_text( ) }|
        ).

        out->write(
          'RAP transaction rolled back.'
        ).

        out->write(
          'FINAL TEST RESULT: FAILED'
        ).


    ENDTRY.


    out->write( lc_separator ).


  ENDMETHOD.
ENDCLASS.
