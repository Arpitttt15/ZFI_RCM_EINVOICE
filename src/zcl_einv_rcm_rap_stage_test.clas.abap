
CLASS zcl_einv_rcm_rap_stage_test DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.

    INTERFACES if_oo_adt_classrun.

  PRIVATE SECTION.

    CONSTANTS:
      gc_bukrs   TYPE bukrs VALUE '1000',
      gc_year    TYPE gjahr VALUE '2026',
      gc_type    TYPE zei_invrefnum-doc_type VALUE 'RE',
      gc_bupla   TYPE bupla VALUE '1027',
      gc_gstin   TYPE string VALUE '27AACCM1261A1Z3',

      gc_dom_doc TYPE zei_j_1ig_docno
        VALUE '5100000040',

      gc_imp_doc TYPE zei_j_1ig_docno
        VALUE '5100000157',

      gc_sep TYPE string
        VALUE '=================================================='.


    TYPES:
      BEGIN OF ty_counts,
        json_count    TYPE i,
        request_count TYPE i,
        irn_count     TYPE i,
        log_count     TYPE i,
      END OF ty_counts.


    TYPES:
      BEGIN OF ty_tran,
        taxsch      TYPE string,
        suptyp      TYPE string,
        regrev      TYPE string,
        igstonintra TYPE string,
      END OF ty_tran,

      BEGIN OF ty_doc,
        typ TYPE string,
        no  TYPE string,
        dt  TYPE string,
      END OF ty_doc,

      BEGIN OF ty_seller,
        gstin TYPE string,
        lglnm TYPE string,
        addr1 TYPE string,
        loc   TYPE string,
        stcd  TYPE string,
        pin   TYPE i,
      END OF ty_seller,

      BEGIN OF ty_buyer,
        gstin TYPE string,
        pos   TYPE string,
        stcd  TYPE string,
      END OF ty_buyer,

      BEGIN OF ty_item,
        slno       TYPE string,
        isservc    TYPE string,
        hsncd      TYPE string,
        orgcntry   TYPE string,
        assamt     TYPE zcl_einv_rcm=>ty_amount,
        gstrt      TYPE zcl_einv_rcm=>ty_rate,
        igstamt    TYPE zcl_einv_rcm=>ty_amount,
        cgstamt    TYPE zcl_einv_rcm=>ty_amount,
        sgstamt    TYPE zcl_einv_rcm=>ty_amount,
        totitemval TYPE zcl_einv_rcm=>ty_amount,
      END OF ty_item,

      ty_items TYPE STANDARD TABLE OF
        ty_item WITH EMPTY KEY,

      BEGIN OF ty_values,
        assval    TYPE zcl_einv_rcm=>ty_amount,
        igstval   TYPE zcl_einv_rcm=>ty_amount,
        cgstval   TYPE zcl_einv_rcm=>ty_amount,
        sgstval   TYPE zcl_einv_rcm=>ty_amount,
        totinvval TYPE zcl_einv_rcm=>ty_amount,
      END OF ty_values,

      BEGIN OF ty_payload,
        version    TYPE string,
        trandtls   TYPE ty_tran,
        docdtls    TYPE ty_doc,
        sellerdtls TYPE ty_seller,
        buyerdtls  TYPE ty_buyer,
        itemlist   TYPE ty_items,
        valdtls    TYPE ty_values,
      END OF ty_payload.


    METHODS get_counts
      IMPORTING
        im_docno         TYPE zei_j_1ig_docno
      RETURNING
        VALUE(rs_counts) TYPE ty_counts.


    METHODS run_test
      IMPORTING
        io_out            TYPE REF TO if_oo_adt_classrun_out
        im_docno          TYPE zei_j_1ig_docno
        im_supply         TYPE string
        im_odn            TYPE string
        im_date           TYPE datum
      RETURNING
        VALUE(rv_success) TYPE abap_bool.


    METHODS validate_json
      IMPORTING
        im_json         TYPE string
        im_supply       TYPE string
        im_odn          TYPE string
        im_date         TYPE datum
      RETURNING
        VALUE(rv_error) TYPE string.

ENDCLASS.



CLASS ZCL_EINV_RCM_RAP_STAGE_TEST IMPLEMENTATION.


  METHOD if_oo_adt_classrun~main.

    out->write( gc_sep ).
    out->write( 'RCM E-INVOICE - COMBINED RAP TEST' ).
    out->write( 'SIMULATION ONLY - NO ACTUAL API POST' ).
    out->write( gc_sep ).


    "Productive safety verification

    IF zcl_einv_rcm_request=>is_productive_enabled( )
         <> abap_false.

      out->write(
        'TEST STOPPED: Productive processing is enabled.'
      ).

      RETURN.

    ENDIF.


    "==================================================
    " TEST 01 - RCMIMP
    "==================================================

    DATA(lv_import_ok) = run_test(
      io_out    = out
      im_docno  = gc_imp_doc
      im_supply = 'RCMIMP'
      im_odn    = '5100000157100026'
      im_date   = '20261030'
    ).


    IF lv_import_ok <> abap_true.

      out->write( gc_sep ).
      out->write( 'RCMIMP: FAILED' ).
      out->write( 'RCMDOM: NOT EXECUTED' ).
      out->write( 'FINAL COMBINED TEST RESULT: FAILED' ).
      out->write( gc_sep ).

      RETURN.

    ENDIF.


    "==================================================
    " TEST 02 - RCMDOM regression
    "==================================================

    DATA(lv_domestic_ok) = run_test(
      io_out    = out
      im_docno  = gc_dom_doc
      im_supply = 'RCMDOM'
      im_odn    = '5100000040100026'
      im_date   = '20260504'
    ).


    "==================================================
    " FINAL RESULT
    "==================================================

    out->write( gc_sep ).
    out->write( 'COMBINED TEST SUMMARY' ).
    out->write( gc_sep ).

    out->write( 'RCMIMP: PASSED' ).

    IF lv_domestic_ok = abap_true.

      out->write( 'RCMDOM: PASSED' ).
      out->write( 'FINAL COMBINED TEST RESULT: SUCCESS' ).

    ELSE.

      out->write( 'RCMDOM: FAILED' ).
      out->write( 'FINAL COMBINED TEST RESULT: FAILED' ).

    ENDIF.

    out->write( gc_sep ).

  ENDMETHOD.


  METHOD get_counts.

    SELECT COUNT( * )
      FROM ztsd_einv_json
      WHERE bukrs    = @gc_bukrs
        AND docno    = @im_docno
        AND doc_year = @gc_year
        AND doc_type = @gc_type
      INTO @rs_counts-json_count.


    SELECT COUNT( * )
      FROM zteinv_rcm_req
      WHERE bukrs    = @gc_bukrs
        AND docno    = @im_docno
        AND doc_year = @gc_year
        AND doc_type = @gc_type
      INTO @rs_counts-request_count.


    SELECT COUNT( * )
      FROM zei_invrefnum
      WHERE bukrs    = @gc_bukrs
        AND docno    = @im_docno
        AND doc_year = @gc_year
        AND doc_type = @gc_type
      INTO @rs_counts-irn_count.


    SELECT COUNT( * )
      FROM ztsd_ei_log
      WHERE bukrs    = @gc_bukrs
        AND docno    = @im_docno
        AND doc_year = @gc_year
        AND doc_type = @gc_type
      INTO @rs_counts-log_count.

  ENDMETHOD.


  METHOD run_test.

    DATA:
      lv_stage         TYPE string,
      lv_error         TYPE string,
      lv_expected_json TYPE string,
      lv_json_status   TYPE c LENGTH 1,
      lv_json_message  TYPE string.

    rv_success = abap_false.

    io_out->write( gc_sep ).
    io_out->write( |SCENARIO: { im_supply }| ).
    io_out->write( |Document: { im_docno }| ).
    io_out->write( gc_sep ).


    "==================================================
    " STEP 01 - Initial database verification
    "==================================================

    DATA(ls_before) = get_counts(
      im_docno = im_docno
    ).

    io_out->write(
      |Initial JSON Records   : { ls_before-json_count }|
    ).
    io_out->write(
      |Initial Request Records: { ls_before-request_count }|
    ).
    io_out->write(
      |Initial IRN Records    : { ls_before-irn_count }|
    ).
    io_out->write(
      |Initial Log Records    : { ls_before-log_count }|
    ).


    IF ls_before IS NOT INITIAL.

      io_out->write(
        'TEST STOPPED: Existing database records found.'
      ).

      RETURN.

    ENDIF.

    io_out->write(
      'STEP 01 - INITIAL DATABASE STATE VALID'
    ).


    TRY.

        DO 1 TIMES.

          "============================================
          " STEP 02 - Execute RAP simulation action
          "============================================

          lv_stage = 'RAP ACTION EXECUTION'.

          MODIFY ENTITIES OF zi_billing_inv_rcm
            ENTITY RcmInvoice
            EXECUTE StageSimulation
            FROM VALUE #(
              (
                CompanyCode     = gc_bukrs
                BillingDocument = im_docno
                FiscalYear      = gc_year
              )
            )
            FAILED DATA(ls_action_failed)
            REPORTED DATA(ls_action_reported).


          LOOP AT ls_action_reported-rcminvoice
            INTO DATA(ls_action_msg).

            IF ls_action_msg-%msg IS BOUND.

              io_out->write(
                ls_action_msg-%msg->if_message~get_text( )
              ).

            ENDIF.

          ENDLOOP.


          IF ls_action_failed IS NOT INITIAL.

            lv_error = 'RAP staging action failed.'.

            EXIT.

          ENDIF.

          io_out->write(
            'STEP 02 - RAP ACTION SUCCESSFUL'
          ).


          "============================================
          " STEP 03 - Verify request buffer
          "============================================

          lv_stage = 'REQUEST BUFFER VERIFICATION'.

          READ ENTITIES OF zi_einv_rcm_req
            ENTITY RcmRequest
            ALL FIELDS
            WITH VALUE #(
              (
                CompanyCode        = gc_bukrs
                AccountingDocument = im_docno
                FiscalYear         = gc_year
                DocumentType       = gc_type
              )
            )
            RESULT DATA(lt_requests)
            FAILED DATA(ls_request_failed).


          IF ls_request_failed IS NOT INITIAL
             OR lines( lt_requests ) <> 1.

            lv_error = 'Request buffer read failed.'.

            EXIT.

          ENDIF.


          DATA(ls_request) = lt_requests[ 1 ].


          IF ls_request-ProcessingMode <> 'T'
             OR ls_request-RequestStatus <> 'SIMULATED'
             OR ls_request-AttemptCount <> 0
             OR ls_request-SelfInvoiceNumber <> im_odn
             OR ls_request-SelfInvoiceDate <> im_date
             OR ls_request-RecipientGSTIN <> gc_gstin
             OR ls_request-BusinessPlace <> gc_bupla.

            lv_error = 'Request buffer mismatch.'.

            io_out->write( ls_request ).

            EXIT.

          ENDIF.


          io_out->write(
            'STEP 03 - PROCESSING REQUEST VERIFIED'
          ).

          io_out->write(
            |Processing Mode : { ls_request-ProcessingMode }|
          ).

          io_out->write(
            |Request Status  : { ls_request-RequestStatus }|
          ).

          io_out->write(
            |Attempt Count   : { ls_request-AttemptCount }|
          ).

          io_out->write(
            |Self-Invoice No.: { ls_request-SelfInvoiceNumber }|
          ).


          "============================================
          " STEP 04 - Verify JSON buffer
          "============================================

          lv_stage = 'JSON BUFFER VERIFICATION'.

          READ ENTITIES OF zi_einv_rcm_req
            ENTITY RcmRequest BY \_Payload
            FIELDS ( JsonPayload )
            WITH VALUE #(
              (
                CompanyCode        = gc_bukrs
                AccountingDocument = im_docno
                FiscalYear         = gc_year
                DocumentType       = gc_type
              )
            )
            RESULT DATA(lt_payload)
            FAILED DATA(ls_payload_failed).


          IF ls_payload_failed IS NOT INITIAL
             OR lines( lt_payload ) <> 1.

            lv_error = 'Dependent JSON buffer read failed.'.

            EXIT.

          ENDIF.


          DATA(lv_json) = lt_payload[ 1 ]-JsonPayload.


          IF lv_json IS INITIAL.

            lv_error = 'JSON payload is empty.'.

            EXIT.

          ENDIF.


          "Compare against existing JSON generator

          DATA(lo_rcm) = NEW zcl_einv_rcm( ).

          lo_rcm->create_full_json_preview(
            EXPORTING
              im_bukrs   = gc_bukrs
              im_docno   = im_docno
              im_year    = gc_year
            IMPORTING
              ev_json    = lv_expected_json
              ev_status  = lv_json_status
              ev_message = lv_json_message
          ).


          IF lv_json_status <> zcl_einv_rcm=>gc_success
             OR lv_expected_json <> lv_json.

            lv_error = 'Staged JSON does not match generator.'.

            io_out->write( lv_json_message ).

            EXIT.

          ENDIF.


          "Supply-specific validation

          lv_stage = 'SUPPLY-SPECIFIC JSON VALIDATION'.

          lv_error = validate_json(
            im_json   = lv_json
            im_supply = im_supply
            im_odn    = im_odn
            im_date   = im_date
          ).


          IF lv_error IS NOT INITIAL.

            io_out->write( lv_json ).

            EXIT.

          ENDIF.


          io_out->write(
            |{ im_supply } JSON VALIDATION PASSED|
          ).

          io_out->write(
            'STEP 04 - DEPENDENT JSON VERIFIED'
          ).

          io_out->write(
            |JSON Length: { strlen( lv_json ) }|
          ).

          io_out->write( lv_json ).


          "============================================
          " STEP 05 - RAP save simulation
          "============================================

          lv_stage = 'COMBINED SAVE SIMULATION'.

          COMMIT ENTITIES IN SIMULATION MODE

            RESPONSE OF zi_billing_inv_rcm
            FAILED DATA(ls_invoice_save_failed)
            REPORTED DATA(ls_invoice_save_reported)

            RESPONSE OF zi_einv_rcm_req
            FAILED DATA(ls_request_save_failed)
            REPORTED DATA(ls_request_save_reported).

          DATA(lv_save_subrc) = sy-subrc.

          io_out->write(
            |Save Return Code: { lv_save_subrc }|
          ).


          LOOP AT ls_invoice_save_reported-rcminvoice
            INTO DATA(ls_invoice_msg).

            IF ls_invoice_msg-%msg IS BOUND.

              io_out->write(
                ls_invoice_msg-%msg->if_message~get_text( )
              ).

            ENDIF.

          ENDLOOP.


          LOOP AT ls_request_save_reported-rcmrequest
            INTO DATA(ls_request_msg).

            IF ls_request_msg-%msg IS BOUND.

              io_out->write(
                ls_request_msg-%msg->if_message~get_text( )
              ).

            ENDIF.

          ENDLOOP.


          LOOP AT ls_request_save_reported-requestpayload
            INTO DATA(ls_payload_msg).

            IF ls_payload_msg-%msg IS BOUND.

              io_out->write(
                ls_payload_msg-%msg->if_message~get_text( )
              ).

            ENDIF.

          ENDLOOP.


          IF lv_save_subrc <> 0
             OR ls_invoice_save_failed IS NOT INITIAL
             OR ls_request_save_failed IS NOT INITIAL.

            lv_error = 'Combined RAP save simulation failed.'.

            EXIT.

          ENDIF.


          io_out->write(
            'STEP 05 - COMBINED SAVE SIMULATION SUCCESSFUL'
          ).

        ENDDO.

      CATCH cx_root INTO DATA(lx_error).

        lv_error = lx_error->get_text( ).

    ENDTRY.


    "==================================================
    " STEP 06 - Rollback on success or failure
    "==================================================

    ROLLBACK ENTITIES.

    io_out->write(
      'STEP 06 - RAP TRANSACTION CLEARED'
    ).


    "==================================================
    " STEP 07 - Verify permanent database state
    "==================================================

    DATA(ls_after) = get_counts(
      im_docno = im_docno
    ).

    io_out->write(
      |Permanent JSON Records   : { ls_after-json_count }|
    ).
    io_out->write(
      |Permanent Request Records: { ls_after-request_count }|
    ).
    io_out->write(
      |Permanent IRN Records    : { ls_after-irn_count }|
    ).
    io_out->write(
      |Permanent Log Records    : { ls_after-log_count }|
    ).


    IF ls_after <> ls_before.

      io_out->write(
        'ERROR: UNEXPECTED DATABASE RECORDS FOUND.'
      ).

      RETURN.

    ENDIF.

    io_out->write(
      'STEP 07 - DATABASE STATE UNCHANGED'
    ).


    IF lv_error IS NOT INITIAL.

      io_out->write( |Failed Stage: { lv_stage }| ).
      io_out->write( |Error: { lv_error }| ).
      io_out->write( |{ im_supply }: FAILED| ).

      RETURN.

    ENDIF.


    rv_success = abap_true.

    io_out->write( |{ im_supply }: PASSED| ).
    io_out->write( gc_sep ).

  ENDMETHOD.


  METHOD validate_json.

    DATA:
      ls_payload        TYPE ty_payload,
      lv_expected_count TYPE i,
      lv_expected_base  TYPE zcl_einv_rcm=>ty_amount,
      lv_expected_igst  TYPE zcl_einv_rcm=>ty_amount,
      lv_expected_total TYPE zcl_einv_rcm=>ty_amount,
      lv_item_base      TYPE zcl_einv_rcm=>ty_amount,
      lv_item_igst      TYPE zcl_einv_rcm=>ty_amount,
      lv_origin_country TYPE string,
      lt_mapping        TYPE /ui2/cl_json=>name_mappings.

    CLEAR rv_error.


    "==================================================
    " STEP 01 - JSON mapping
    "==================================================

    lt_mapping = VALUE #(
      ( abap = 'VERSION'    json = 'Version' )
      ( abap = 'TRANDTLS'   json = 'TranDtls' )
      ( abap = 'DOCDTLS'    json = 'DocDtls' )
      ( abap = 'SELLERDTLS' json = 'SellerDtls' )
      ( abap = 'BUYERDTLS'  json = 'BuyerDtls' )
      ( abap = 'ITEMLIST'   json = 'ItemList' )
      ( abap = 'VALDTLS'    json = 'ValDtls' )

      ( abap = 'TAXSCH'     json = 'TaxSch' )
      ( abap = 'SUPTYP'     json = 'SupTyp' )
      ( abap = 'REGREV'     json = 'RegRev' )
      ( abap = 'IGSTONINTRA' json = 'IgstOnIntra' )

      ( abap = 'TYP'       json = 'Typ' )
      ( abap = 'NO'        json = 'No' )
      ( abap = 'DT'        json = 'Dt' )

      ( abap = 'GSTIN'     json = 'Gstin' )
      ( abap = 'LGLNM'     json = 'LglNm' )
      ( abap = 'ADDR1'     json = 'Addr1' )
      ( abap = 'LOC'       json = 'Loc' )
      ( abap = 'STCD'      json = 'Stcd' )
      ( abap = 'PIN'       json = 'Pin' )
      ( abap = 'POS'       json = 'Pos' )

      ( abap = 'SLNO'      json = 'SlNo' )
      ( abap = 'ISSERVC'   json = 'IsServc' )
      ( abap = 'HSNCD'     json = 'HsnCd' )
      ( abap = 'ORGCNTRY'  json = 'OrgCntry' )
      ( abap = 'ASSAMT'    json = 'AssAmt' )
      ( abap = 'GSTRT'     json = 'GstRt' )
      ( abap = 'IGSTAMT'   json = 'IgstAmt' )
      ( abap = 'CGSTAMT'   json = 'CgstAmt' )
      ( abap = 'SGSTAMT'   json = 'SgstAmt' )
      ( abap = 'TOTITEMVAL' json = 'TotItemVal' )

      ( abap = 'ASSVAL'    json = 'AssVal' )
      ( abap = 'IGSTVAL'   json = 'IgstVal' )
      ( abap = 'CGSTVAL'   json = 'CgstVal' )
      ( abap = 'SGSTVAL'   json = 'SgstVal' )
      ( abap = 'TOTINVVAL' json = 'TotInvVal' )
    ).


    /ui2/cl_json=>deserialize(
      EXPORTING
        json          = im_json
        name_mappings = lt_mapping
      CHANGING
        data          = ls_payload
    ).


    "==================================================
    " STEP 02 - Common JSON header validation
    "==================================================

    DATA(lv_date) =
      |{ im_date+6(2) }/| &&
      |{ im_date+4(2) }/| &&
      |{ im_date(4) }|.


    IF ls_payload-version <> '1.2'
       OR ls_payload-trandtls-taxsch <> 'GST'
       OR ls_payload-trandtls-suptyp <> im_supply
       OR ls_payload-trandtls-regrev <> 'Y'
       OR ls_payload-trandtls-igstonintra <> 'N'
       OR ls_payload-docdtls-typ <> 'INV'
       OR ls_payload-docdtls-no <> im_odn
       OR ls_payload-docdtls-dt <> lv_date
       OR ls_payload-sellerdtls-gstin <> 'URP'
       OR ls_payload-sellerdtls-lglnm IS INITIAL
       OR ls_payload-sellerdtls-addr1 IS INITIAL
       OR ls_payload-sellerdtls-loc IS INITIAL
       OR ls_payload-buyerdtls-gstin <> gc_gstin
       OR ls_payload-buyerdtls-pos <> '27'
       OR ls_payload-buyerdtls-stcd <> '27'.

      rv_error = 'Common JSON header validation failed.'.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 03 - Scenario-specific validation
    "==================================================

    CASE im_supply.

      WHEN 'RCMIMP'.

        lv_expected_count = 6.
        lv_expected_base  = 13500.
        lv_expected_igst  = 675.
        lv_expected_total = 14175.


        IF ls_payload-sellerdtls-stcd <> '96'
           OR ls_payload-sellerdtls-pin IS NOT INITIAL.

          rv_error = 'Invalid RCMIMP seller state/PIN.'.

          RETURN.

        ENDIF.


        SELECT SINGLE country
          FROM i_supplier
          WHERE supplier = '0000200272'
          INTO @DATA(lv_country).

        IF sy-subrc <> 0.

          rv_error = 'Foreign supplier master not found.'.

          RETURN.

        ENDIF.


        lv_origin_country = CONV string( lv_country ).

        CONDENSE lv_origin_country.

        TRANSLATE lv_origin_country TO UPPER CASE.


        IF strlen( lv_origin_country ) <> 2
           OR lv_origin_country = 'IN'
           OR lv_origin_country
                CN 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'.

          rv_error = 'Invalid foreign country.'.

          RETURN.

        ENDIF.


      WHEN 'RCMDOM'.

        lv_expected_count = 1.
        lv_expected_base  = 510.
        lv_expected_igst  = '25.50'.
        lv_expected_total = '535.50'.


        IF ls_payload-sellerdtls-stcd IS INITIAL
           OR ls_payload-sellerdtls-stcd = '96'
           OR ls_payload-sellerdtls-pin < 100000
           OR ls_payload-sellerdtls-pin > 999999.

          rv_error = 'Invalid domestic seller state/PIN.'.

          RETURN.

        ENDIF.


      WHEN OTHERS.

        rv_error = 'Unsupported test supply type.'.

        RETURN.

    ENDCASE.


    "==================================================
    " STEP 04 - Invoice value validation
    "==================================================

    IF lines( ls_payload-itemlist ) <> lv_expected_count
       OR ls_payload-valdtls-assval <> lv_expected_base
       OR ls_payload-valdtls-igstval <> lv_expected_igst
       OR ls_payload-valdtls-cgstval <> 0
       OR ls_payload-valdtls-sgstval <> 0
       OR ls_payload-valdtls-totinvval <> lv_expected_total.

      rv_error = |{ im_supply }: Invoice totals mismatch.|.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 05 - Individual freight item validation
    "==================================================

    LOOP AT ls_payload-itemlist INTO DATA(ls_item).

      DATA(lv_index) = sy-tabix.


      IF im_supply = 'RCMIMP'.

        "1000, 1500, 2000, 2500, 3000, 3500

        lv_item_base = 500 * ( lv_index + 1 ).

        IF ls_item-orgcntry <> lv_origin_country.

          rv_error =
            |Item { ls_item-slno }: Origin country mismatch.|.

          RETURN.

        ENDIF.

      ELSE.

        lv_item_base = 510.

        IF ls_item-orgcntry IS NOT INITIAL.

          rv_error =
            'Unexpected origin country in domestic JSON.'.

          RETURN.

        ENDIF.

      ENDIF.


      lv_item_igst = lv_item_base * 5 / 100.


      IF ls_item-slno <> |{ lv_index }|
         OR ls_item-isservc <> 'Y'
         OR ls_item-hsncd <> '9967'
         OR ls_item-gstrt <> 5
         OR ls_item-assamt <> lv_item_base
         OR ls_item-igstamt <> lv_item_igst
         OR ls_item-cgstamt <> 0
         OR ls_item-sgstamt <> 0
         OR ls_item-totitemval <>
              ( lv_item_base + lv_item_igst ).

        rv_error =
          |{ im_supply }: Item { ls_item-slno } mismatch.|.

        RETURN.

      ENDIF.

    ENDLOOP.


    CLEAR rv_error.

  ENDMETHOD.
ENDCLASS.
