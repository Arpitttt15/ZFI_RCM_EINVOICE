CLASS zcl_einv_rcm_request DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.

    CONSTANTS:
      gc_success   TYPE c LENGTH 1 VALUE 'S',
      gc_error     TYPE c LENGTH 1 VALUE 'E',
      gc_duplicate TYPE c LENGTH 1 VALUE 'D'.

    TYPES:

      BEGIN OF ty_result,
        status        TYPE c LENGTH 1,
        message       TYPE string,
        companycode   TYPE bukrs,
        documentno    TYPE zei_j_1ig_docno,
        fiscalyear    TYPE gjahr,
        documenttype  TYPE zei_invrefnum-doc_type,
        businessplace TYPE zei_invrefnum-bupla,
        gstin         TYPE string,
        odn           TYPE string,
        odn_date      TYPE d,
        json_payload  TYPE string,
      END OF ty_result.

    METHODS stage_simulation
      IMPORTING
        im_bukrs         TYPE bukrs
        im_docno         TYPE zei_j_1ig_docno
        im_year          TYPE gjahr
      RETURNING
        VALUE(rs_result) TYPE ty_result.

    METHODS stage_productive
      IMPORTING
        im_bukrs         TYPE bukrs
        im_docno         TYPE zei_j_1ig_docno
        im_year          TYPE gjahr
      RETURNING
        VALUE(rs_result) TYPE ty_result.

    CLASS-METHODS is_productive_enabled
      RETURNING
        VALUE(rv_enabled) TYPE abap_bool.

    CLASS-METHODS is_productive_state_allowed
      IMPORTING
        is_request         TYPE zi_einv_rcm_req
        iv_json            TYPE string
        iv_dispatch        TYPE abap_bool DEFAULT abap_false
        iv_save_validation TYPE abap_bool DEFAULT abap_false
      RETURNING
        VALUE(rv_allowed)  TYPE abap_bool.


    CLASS-METHODS is_live_document_allowed
      IMPORTING
        im_bukrs          TYPE bukrs
        im_docno          TYPE zei_j_1ig_docno
        im_year           TYPE gjahr
        im_type           TYPE zei_invrefnum-doc_type
      RETURNING
        VALUE(rv_allowed) TYPE abap_bool.

  PROTECTED SECTION.

  PRIVATE SECTION.

    "==================================================
    " Productive processing safety switch
    "
    " DO NOT ENABLE until productive verification
    " and provider certification are completed.
    "==================================================

    CONSTANTS gc_productive_enabled
   TYPE abap_bool VALUE abap_true.

    CONSTANTS gc_customizing_enabled
      TYPE abap_bool VALUE abap_true.

    CONSTANTS gc_production_enabled
      TYPE abap_bool VALUE abap_false.

    "==================================================
    " JSON validation structures
    "==================================================

    TYPES:

      BEGIN OF ty_docdtls,
        typ TYPE string,
        no  TYPE string,
        dt  TYPE string,
      END OF ty_docdtls,

      BEGIN OF ty_buyerdtls,
        gstin TYPE string,
        pos   TYPE string,
        stcd  TYPE string,
      END OF ty_buyerdtls,

      BEGIN OF ty_sellerdtls,
        gstin TYPE string,
        lglnm TYPE string,
        addr1 TYPE string,
        loc   TYPE string,
        stcd  TYPE string,
        pin   TYPE i,
      END OF ty_sellerdtls,

      BEGIN OF ty_trandtls,
        taxsch      TYPE string,
        suptyp      TYPE string,
        regrev      TYPE string,
        igstonintra TYPE string,
      END OF ty_trandtls,

      BEGIN OF ty_payload_item,
        slno     TYPE string,
        isservc  TYPE string,
        hsncd    TYPE string,
        orgcntry TYPE string,
        assamt   TYPE zcl_einv_rcm=>ty_amount,
        gstrt    TYPE zcl_einv_rcm=>ty_rate,
        cgstamt  TYPE zcl_einv_rcm=>ty_amount,
        sgstamt  TYPE zcl_einv_rcm=>ty_amount,
        igstamt  TYPE zcl_einv_rcm=>ty_amount,
      END OF ty_payload_item,

      ty_payload_items TYPE STANDARD TABLE OF
        ty_payload_item WITH EMPTY KEY,

      BEGIN OF ty_valdtls,
        assval    TYPE zcl_einv_rcm=>ty_amount,
        cgstval   TYPE zcl_einv_rcm=>ty_amount,
        sgstval   TYPE zcl_einv_rcm=>ty_amount,
        igstval   TYPE zcl_einv_rcm=>ty_amount,
        totinvval TYPE zcl_einv_rcm=>ty_amount,
      END OF ty_valdtls,

      BEGIN OF ty_payload_header,
        version    TYPE string,
        docdtls    TYPE ty_docdtls,
        buyerdtls  TYPE ty_buyerdtls,
        sellerdtls TYPE ty_sellerdtls,
        trandtls   TYPE ty_trandtls,
        itemlist   TYPE ty_payload_items,
        valdtls    TYPE ty_valdtls,
      END OF ty_payload_header.

    METHODS stage_request
      IMPORTING
        im_bukrs         TYPE bukrs
        im_docno         TYPE zei_j_1ig_docno
        im_year          TYPE gjahr
        im_mode          TYPE zteinv_rcm_req-proc_mode
      RETURNING
        VALUE(rs_result) TYPE ty_result.

    CLASS-METHODS validate_supply_payload
      IMPORTING
        is_header       TYPE zcl_einv_rcm=>ty_header
        is_payload      TYPE ty_payload_header
      RETURNING
        VALUE(rv_error) TYPE string.

    CLASS-METHODS is_productive_document_type
      IMPORTING
        iv_document_type  TYPE zei_invrefnum-doc_type
      RETURNING
        VALUE(rv_allowed) TYPE abap_bool.

ENDCLASS.



CLASS zcl_einv_rcm_request IMPLEMENTATION.


  METHOD stage_simulation.

    rs_result = stage_request(
      im_bukrs = im_bukrs
      im_docno = im_docno
      im_year  = im_year
      im_mode  = 'T'
    ).

  ENDMETHOD.


  METHOD stage_productive.

    rs_result = stage_request(
      im_bukrs = im_bukrs
      im_docno = im_docno
      im_year  = im_year
      im_mode  = 'P'
    ).

  ENDMETHOD.


  METHOD is_productive_enabled.

    rv_enabled = xsdbool(
      gc_productive_enabled = abap_true
      AND sy-mandt = '100'
      AND (
        ( sy-sysid = 'ELN'
          AND gc_customizing_enabled = abap_true )
        OR
        ( sy-sysid = 'FYU'
          AND gc_production_enabled = abap_true )
      )
    ).

  ENDMETHOD.


  METHOD stage_request.

    DATA:
      ls_header         TYPE zcl_einv_rcm=>ty_header,
      ls_payload_header TYPE ty_payload_header,
      lv_target_status  TYPE zteinv_rcm_req-req_status,
      lv_status         TYPE c LENGTH 1,
      lv_message        TYPE string,
      lv_json           TYPE string,
      lv_gstin          TYPE string.

    CLEAR rs_result.

    rs_result-status = gc_error.

    rs_result-companycode = im_bukrs.
    rs_result-documentno  = im_docno.
    rs_result-fiscalyear  = im_year.

    "==================================================
    " STEP 01 - Determine processing mode
    "==================================================

    CASE im_mode.

      WHEN 'T'.

        lv_target_status = 'SIMULATED'.

        "Restrict simulation to designated test documents

        IF im_bukrs <> '1000'
           OR im_year <> '2026'
           OR ( im_docno <> '5100000040'
            AND im_docno <> '5100000157' ).

          rs_result-message =
            'Only the designated test document is permitted.'.

          RETURN.

        ENDIF.

      WHEN 'P'.

        IF is_productive_enabled( ) <> abap_true.

          rs_result-message =
            'Productive request staging is disabled.'.

          RETURN.

        ENDIF.

        lv_target_status = 'QUEUED'.

      WHEN OTHERS.

        rs_result-message =
          'Invalid processing mode.'.

        RETURN.

    ENDCASE.

    "==================================================
    " STEP 02 - Validate document identity
    "==================================================

    IF im_bukrs IS INITIAL
       OR im_docno IS INITIAL
       OR im_year IS INITIAL.

      rs_result-message =
        'Incomplete accounting document identity.'.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 03 - Read eligible RCM document
    "==================================================

    DATA(lo_rcm) = NEW zcl_einv_rcm( ).

    lo_rcm->get_document_data(
      EXPORTING
        im_bukrs   = im_bukrs
        im_docno   = im_docno
        im_year    = im_year
      IMPORTING
        es_header  = ls_header
        ev_status  = lv_status
        ev_message = lv_message
    ).

    IF lv_status <> zcl_einv_rcm=>gc_success.

      rs_result-message = lv_message.

      IF rs_result-message IS INITIAL.

        rs_result-message =
          'RCM document validation failed.'.

      ENDIF.

      RETURN.

    ENDIF.

    rs_result-documenttype =
      ls_header-billingdocumenttype.

    rs_result-businessplace =
      ls_header-businessplace.

    rs_result-odn_date =
      ls_header-postingdate.

    "==================================================
    " STEP 04 - Restrict enabled document types
    "==================================================

    IF ( im_mode = 'T'
      AND ( rs_result-documenttype <> 'RE'
            OR ls_header-einvoicedocumenttype <> 'INV' ) )
    OR ( im_mode = 'P'
         AND is_productive_document_type(
               iv_document_type = rs_result-documenttype
             ) <> abap_true ).

      rs_result-message =
        'Document type not enabled for IRN processing.'.

      RETURN.

    ENDIF.
    "Controlled live execution scope
    IF im_mode = 'P'
       AND is_live_document_allowed(
             im_bukrs = im_bukrs
             im_docno = im_docno
             im_year  = im_year
             im_type  = rs_result-documenttype
           ) <> abap_true.

      rs_result-message =
        'Document is outside the permitted live execution scope.'.

      RETURN.

    ENDIF.

    IF rs_result-businessplace IS INITIAL
       OR rs_result-odn_date IS INITIAL.

      rs_result-message =
        'Business place or posting date is missing.'.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 05 - Prevent duplicate IRN generation
    "
    " Restored original validation.
    "==================================================

    SELECT COUNT( * )
      FROM zei_invrefnum
      WHERE bukrs    = @im_bukrs
        AND docno    = @im_docno
        AND doc_year = @im_year
        AND doc_type = @rs_result-documenttype
      INTO @DATA(lv_irn_count).

    IF lv_irn_count <> 0.

      rs_result-message =
        'Existing IRN record found.'.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 06 - Generate complete RCM JSON
    "==================================================

    CLEAR:
      lv_status,
      lv_message,
      lv_json.

    lo_rcm->create_full_json_preview(
      EXPORTING
        im_bukrs   = im_bukrs
        im_docno   = im_docno
        im_year    = im_year
      IMPORTING
        ev_json    = lv_json
        ev_status  = lv_status
        ev_message = lv_message
    ).

    IF lv_status <> zcl_einv_rcm=>gc_success
       OR lv_json IS INITIAL.

      rs_result-message = lv_message.

      IF rs_result-message IS INITIAL.

        rs_result-message =
          'RCM JSON generation failed.'.

      ENDIF.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 07 - Deserialize JSON header
    "==================================================

    TRY.

        /ui2/cl_json=>deserialize(
          EXPORTING
            json = lv_json
          CHANGING
            data = ls_payload_header
        ).

      CATCH cx_root.

        rs_result-message =
          'Generated JSON could not be interpreted.'.

        RETURN.

    ENDTRY.

    "==================================================
    " STEP 08 - Validate self-invoice number
    "==================================================

    IF ls_payload_header-docdtls-no IS INITIAL
       OR strlen( ls_payload_header-docdtls-no ) > 16.

      rs_result-message =
        'Invalid self-invoice document number.'.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 09 - Common supply-specific validation
    "
    " Supports RCMDOM and RCMIMP.
    "==================================================

    DATA(lv_supply_error) = validate_supply_payload(
      is_header  = ls_header
      is_payload = ls_payload_header
    ).

    IF lv_supply_error IS NOT INITIAL.

      rs_result-message = lv_supply_error.

      RETURN.

    ENDIF.

    "Additional simulation fixture protection

    IF im_mode = 'T'.

      DATA(lv_expected_supply_type) =
        COND string(
          WHEN im_docno = '5100000157'
          THEN 'RCMIMP'
          ELSE 'RCMDOM'
        ).

      IF ls_payload_header-trandtls-suptyp <>
           lv_expected_supply_type.

        rs_result-message =
          'Simulation document supply type mismatch.'.

        RETURN.

      ENDIF.

    ENDIF.

    "==================================================
    " STEP 10 - Validate self-invoice date
    "==================================================

    DATA(lv_odn_date) = rs_result-odn_date.

    DATA(lv_expected_date) =
      |{ lv_odn_date+6(2) }/| &&
      |{ lv_odn_date+4(2) }/| &&
      |{ lv_odn_date(4) }|.

    IF ls_payload_header-docdtls-dt <> lv_expected_date.

      rs_result-message =
        'Self-invoice date does not match posting date.'.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 11 - Determine recipient GSTIN
    "==================================================

    CLEAR:
      lv_status,
      lv_message,
      lv_gstin.

    lo_rcm->get_recipient_gstin(
      EXPORTING
        im_bukrs   = im_bukrs
        im_bupla   = rs_result-businessplace
      IMPORTING
        ev_gstin   = lv_gstin
        ev_status  = lv_status
        ev_message = lv_message
    ).

    IF lv_status <> zcl_einv_rcm=>gc_success
       OR strlen( lv_gstin ) <> 15.

      rs_result-message = lv_message.

      IF rs_result-message IS INITIAL.

        rs_result-message =
          'Recipient GSTIN validation failed.'.

      ENDIF.

      RETURN.

    ENDIF.

    IF ls_payload_header-buyerdtls-gstin <> lv_gstin.

      rs_result-message =
        'JSON recipient GSTIN does not match business place.'.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 12 - Populate validated result
    "==================================================

    rs_result-gstin = lv_gstin.

    rs_result-odn =
      ls_payload_header-docdtls-no.

    rs_result-json_payload = lv_json.

    "==================================================
    " STEP 13 - Check existing RAP processing request
    "==================================================

    READ ENTITIES OF zi_einv_rcm_req

      ENTITY rcmrequest

      ALL FIELDS

      WITH VALUE #(
        (
          companycode        = im_bukrs
          accountingdocument = im_docno
          fiscalyear         = im_year
          documenttype       = rs_result-documenttype
        )
      )

      RESULT DATA(lt_existing_req)

      FAILED DATA(ls_req_read_failed).

    IF lines( lt_existing_req ) > 1.

      rs_result-message =
        'Multiple processing requests found.'.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 14 - Existing request duplicate handling
    "==================================================

    IF lines( lt_existing_req ) = 1.

      IF ls_req_read_failed IS NOT INITIAL.

        rs_result-message =
          'Existing processing request could not be read.'.

        RETURN.

      ENDIF.

      DATA(ls_existing_req) = lt_existing_req[ 1 ].

      READ ENTITIES OF zi_einv_rcm_req

        ENTITY rcmrequest BY \_payload

        FIELDS ( jsonpayload )

        WITH VALUE #(
          (
            companycode        = im_bukrs
            accountingdocument = im_docno
            fiscalyear         = im_year
            documenttype       = rs_result-documenttype
          )
        )

        RESULT DATA(lt_existing_payload)

        FAILED DATA(ls_payload_read_failed).

      IF ls_payload_read_failed IS NOT INITIAL
         OR lines( lt_existing_payload ) <> 1.

        rs_result-message =
          'Existing request has an invalid JSON payload.'.

        RETURN.

      ENDIF.

      IF ls_existing_req-processingmode = im_mode

         AND ls_existing_req-requeststatus =
               lv_target_status

         AND ls_existing_req-attemptcount = 0

         AND ls_existing_req-businessplace =
               rs_result-businessplace

         AND ls_existing_req-recipientgstin =
               rs_result-gstin

         AND ls_existing_req-selfinvoicenumber =
               rs_result-odn

         AND ls_existing_req-selfinvoicedate =
               rs_result-odn_date

         AND lt_existing_payload[ 1 ]-jsonpayload =
               lv_json.

        rs_result-status = gc_duplicate.

        IF im_mode = 'T'.

          rs_result-message =
            'Simulation request already exists.'.

        ELSE.

          rs_result-message =
            'Productive request already queued.'.

        ENDIF.

      ELSE.

        rs_result-message =
          'Existing request requires reconciliation.'.

      ENDIF.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 15 - Confirm request does not exist
    "==================================================

    IF lines( ls_req_read_failed-rcmrequest ) <> 1.

      rs_result-message =
        'Processing request existence could not be verified.'.

      RETURN.

    ENDIF.

    IF ls_req_read_failed-rcmrequest[ 1 ]-%fail-cause <>
         if_abap_behv=>cause-not_found.

      rs_result-message =
        'Processing request read failed.'.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 16 - Prevent orphan JSON overwrite
    "==================================================

    SELECT COUNT( * )
      FROM ztsd_einv_json
      WHERE bukrs    = @im_bukrs
        AND docno    = @im_docno
        AND doc_year = @im_year
        AND doc_type = @rs_result-documenttype
      INTO @DATA(lv_json_count).

    IF lv_json_count <> 0.

      rs_result-message =
        'Existing JSON without processing request found.'.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 17 - Productive log verification
    "==================================================

    IF im_mode = 'P'.

      SELECT COUNT( * )
        FROM ztsd_ei_log
        WHERE bukrs    = @im_bukrs
          AND docno    = @im_docno
          AND doc_year = @im_year
          AND doc_type = @rs_result-documenttype
        INTO @DATA(lv_log_count).

      IF lv_log_count <> 0.

        rs_result-message =
          'Existing processing log requires review.'.

        RETURN.

      ENDIF.

    ENDIF.

    "==================================================
    " STEP 18 - Prepare administrative information
    "==================================================

    DATA(lv_date) =
      cl_abap_context_info=>get_system_date( ).

    DATA(lv_time) =
      cl_abap_context_info=>get_system_time( ).

    DATA(lv_user) =
      cl_abap_context_info=>get_user_technical_name( ).

    "==================================================
    " STEP 19 - RAP deep create
    "
    " T = SIMULATED
    " P = QUEUED
    "==================================================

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
          %cid = 'RCM_REQUEST_001'

          companycode        = im_bukrs
          accountingdocument = im_docno
          fiscalyear         = im_year
          documenttype       = rs_result-documenttype

          businessplace      = rs_result-businessplace
          recipientgstin     = rs_result-gstin
          selfinvoicenumber  = rs_result-odn
          selfinvoicedate    = rs_result-odn_date

          processingmode     = im_mode
          requeststatus      = lv_target_status
          attemptcount       = 0

          createdby          = lv_user
          creationdate       = lv_date
          creationtime       = lv_time
          changeddate        = lv_date
          changedtime        = lv_time
        )
      )

      CREATE BY \_payload

      FIELDS (
        creationdate
        creationtime
        jsonpayload
      )

      WITH VALUE #(
        (
          %cid_ref = 'RCM_REQUEST_001'

          %target = VALUE #(
            (
              %cid = 'RCM_PAYLOAD_001'

              creationdate = lv_date
              creationtime = lv_time
              jsonpayload  = lv_json
            )
          )
        )
      )

      MAPPED DATA(ls_mapped)

      FAILED DATA(ls_failed)

      REPORTED DATA(ls_reported).

    "==================================================
    " STEP 20 - Verify RAP deep-create result
    "==================================================

    IF ls_failed IS NOT INITIAL
       OR lines( ls_mapped-rcmrequest ) <> 1
       OR lines( ls_mapped-requestpayload ) <> 1.

      rs_result-message =
        'Request staging failed. RAP rollback required.'.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 21 - Successful staging
    "==================================================

    rs_result-status = gc_success.

    IF im_mode = 'T'.

      rs_result-message =
        'Simulation request staged successfully.'.

    ELSE.

      rs_result-message =
        'Productive IRN request queued successfully.'.

    ENDIF.

    "==================================================
    " No explicit COMMIT
    " No explicit ROLLBACK
    " No direct database INSERT
    " No actual HTTP execution
    "
    " Transaction ownership remains with RAP
    " or the external EML consumer.
    "==================================================

  ENDMETHOD.


  METHOD is_productive_document_type.

    rv_allowed = xsdbool(
      iv_document_type = 'RE'
      OR iv_document_type = 'VI'
      OR iv_document_type = 'RR'
      OR iv_document_type = 'VN'
    ).

  ENDMETHOD.


  METHOD is_productive_state_allowed.

    DATA:
      ls_payload_header TYPE ty_payload_header,
      ls_source_header  TYPE zcl_einv_rcm=>ty_header,
      lv_source_status  TYPE c LENGTH 1,
      lv_source_message TYPE string.

    rv_allowed = abap_false.

    IF iv_save_validation = abap_true
   AND ( iv_dispatch = abap_true
      OR ( is_request-requeststatus <> 'QUEUED'
       AND is_request-requeststatus <> 'PROCESSING' ) ).

      RETURN.

    ENDIF.

    "==================================================
    " STEP 01 - Controlled RAP execution validation
    "==================================================
    IF zcl_einv_rcm_result_tx=>is_rap_transition_enabled(
         is_request = is_request
       ) <> abap_true.

      RETURN.

    ENDIF.

    "Enforce live execution scope during productive RAP validation.
    "Preserve isolated ABAP Unit execution.
    IF is_productive_enabled( ) = abap_true
       AND is_live_document_allowed(
             im_bukrs = is_request-companycode
             im_docno = is_request-accountingdocument
             im_year  = is_request-fiscalyear
             im_type  = is_request-documenttype
           ) <> abap_true.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 02 - Validate request identity
    "==================================================

    IF is_request-processingmode <> 'P'

       OR is_productive_document_type(
     iv_document_type = is_request-documenttype
   ) <> abap_true

       OR is_request-companycode IS INITIAL

       OR is_request-accountingdocument IS INITIAL

       OR is_request-fiscalyear IS INITIAL

       OR is_request-businessplace IS INITIAL

       OR is_request-selfinvoicenumber IS INITIAL

       OR is_request-selfinvoicedate IS INITIAL

       OR strlen( is_request-recipientgstin ) <> 15

       OR iv_json IS INITIAL.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 03 - Validate JSON structure
    "==================================================

    TRY.

        /ui2/cl_json=>deserialize(
          EXPORTING
            json = iv_json
          CHANGING
            data = ls_payload_header
        ).

      CATCH cx_root.

        RETURN.

    ENDTRY.

    "==================================================
    " STEP 04 - Validate self-invoice date
    "==================================================

    DATA(lv_date) = is_request-selfinvoicedate.

    DATA(lv_expected_date) =
      |{ lv_date+6(2) }/| &&
      |{ lv_date+4(2) }/| &&
      |{ lv_date(4) }|.

    "==================================================
    " STEP 05 - Match JSON and request metadata
    "==================================================

    IF ls_payload_header-docdtls-no <>
         is_request-selfinvoicenumber

       OR ls_payload_header-docdtls-dt <>
            lv_expected_date

              OR ( ls_payload_header-docdtls-typ <> 'INV'
            AND ls_payload_header-docdtls-typ <> 'CRN' )

       OR ls_payload_header-buyerdtls-gstin <>
            is_request-recipientgstin

       OR ls_payload_header-trandtls-regrev <> 'Y'.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 05A - Read original RCM accounting document
    "
    " Reuse existing eligibility and INR validations.
    "==================================================

    DATA(lo_rcm) = NEW zcl_einv_rcm( ).

    lo_rcm->get_document_data_core(
  EXPORTING
    im_bukrs    = is_request-companycode
    im_docno    = is_request-accountingdocument
    im_year     = is_request-fiscalyear
    iv_internal = iv_save_validation
  IMPORTING
    es_header   = ls_source_header
    ev_status   = lv_source_status
    ev_message  = lv_source_message
).

    IF lv_source_status <> zcl_einv_rcm=>gc_success.

      RETURN.

    ENDIF.

    IF ls_source_header-billingdocumenttype <>
         is_request-documenttype

       OR ls_source_header-businessplace <>
            is_request-businessplace

       OR ls_source_header-postingdate <>
            is_request-selfinvoicedate.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 05B - Validate RCMDOM / RCMIMP payload
    "==================================================

    DATA(lv_supply_error) = validate_supply_payload(
      is_header  = ls_source_header
      is_payload = ls_payload_header
    ).

    IF lv_supply_error IS NOT INITIAL.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 06 - Check existing IRN
    "==================================================

    SELECT COUNT( * )
      FROM zei_invrefnum
      WHERE bukrs    = @is_request-companycode
        AND docno    = @is_request-accountingdocument
        AND doc_year = @is_request-fiscalyear
        AND doc_type = @is_request-documenttype
      INTO @DATA(lv_irn_count).

    IF lv_irn_count <> 0.

      RETURN.

    ENDIF.

    "Validate exact committed request and JSON before submission.
    IF iv_dispatch = abap_true.

      IF is_productive_enabled( ) <> abap_true
         OR zcl_einv_rcm=>is_live_irn_enabled( ) <> abap_true
         OR is_request-attemptcount <> 1
         OR ( is_request-requeststatus <> 'PROCESSING'
              AND is_request-requeststatus <> 'UNKNOWN' ).

        RETURN.

      ENDIF.

      DATA lv_registration_status TYPE c LENGTH 1.

      lo_rcm->get_recipient_gstin(
        EXPORTING
          im_bukrs = is_request-companycode
          im_bupla = is_request-businessplace
        IMPORTING
          ev_gstin   = DATA(lv_current_gstin)
          ev_status  = lv_registration_status
          ev_message = DATA(lv_registration_message)
      ).

      IF lv_registration_status <> zcl_einv_rcm=>gc_success
         OR lv_current_gstin <> is_request-recipientgstin.

        RETURN.

      ENDIF.

      SELECT SINGLE *
        FROM zi_einv_rcm_req
        WHERE companycode        = @is_request-companycode
          AND accountingdocument = @is_request-accountingdocument
          AND fiscalyear         = @is_request-fiscalyear
          AND documenttype       = @is_request-documenttype
        INTO @DATA(ls_dispatch_before).

      IF sy-subrc <> 0
         OR ls_dispatch_before <> is_request.

        RETURN.

      ENDIF.

      SELECT SINGLE einv_json
        FROM ztsd_einv_json
        WHERE bukrs    = @is_request-companycode
          AND docno    = @is_request-accountingdocument
          AND doc_year = @is_request-fiscalyear
          AND doc_type = @is_request-documenttype
        INTO @DATA(lv_dispatch_json).

      rv_allowed = xsdbool(
        sy-subrc = 0
        AND lv_dispatch_json = iv_json
      ).

      RETURN.

    ENDIF.

    "==================================================
    " STEP 07 - Check existing processing log
    "==================================================

    SELECT COUNT( * )
      FROM ztsd_ei_log
      WHERE bukrs    = @is_request-companycode
        AND docno    = @is_request-accountingdocument
        AND doc_year = @is_request-fiscalyear
        AND doc_type = @is_request-documenttype
      INTO @DATA(lv_log_count).

    IF lv_log_count <> 0.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 08 - Read committed request before-image
    "==================================================

    SELECT SINGLE *
      FROM zteinv_rcm_req
      WHERE bukrs    = @is_request-companycode
        AND docno    = @is_request-accountingdocument
        AND doc_year = @is_request-fiscalyear
        AND doc_type = @is_request-documenttype
      INTO @DATA(ls_db_request).

    DATA(lv_exists) = xsdbool( sy-subrc = 0 ).

    "==================================================
    " STEP 09 - Validate permitted state transitions
    "==================================================

    CASE is_request-requeststatus.

      WHEN 'QUEUED'.

        "Initial productive request creation

        IF lv_exists = abap_true
           OR is_request-attemptcount <> 0.

          RETURN.

        ENDIF.

        "Prevent orphan JSON attachment

        SELECT COUNT( * )
          FROM ztsd_einv_json
          WHERE bukrs    = @is_request-companycode
            AND docno    = @is_request-accountingdocument
            AND doc_year = @is_request-fiscalyear
            AND doc_type = @is_request-documenttype
          INTO @DATA(lv_json_count).

        IF lv_json_count <> 0.

          RETURN.

        ENDIF.

        rv_allowed = abap_true.

      WHEN 'PROCESSING'.

        "Claim a previously persisted QUEUED request
        "
        "QUEUED     : Attempt 0
        "PROCESSING : Attempt 1

        IF lv_exists <> abap_true

           OR ls_db_request-proc_mode <> 'P'

           OR ls_db_request-req_status <> 'QUEUED'

           OR ls_db_request-attempt_count <> 0

           OR is_request-attemptcount <> 1.

          RETURN.

        ENDIF.

        "Protect original request identity

        IF ls_db_request-bupla <>
             is_request-businessplace

           OR ls_db_request-gstin <>
                is_request-recipientgstin

           OR ls_db_request-odn <>
                is_request-selfinvoicenumber

           OR ls_db_request-odn_date <>
                is_request-selfinvoicedate

           OR ls_db_request-created_by <>
                is_request-createdby

           OR ls_db_request-created_on <>
                is_request-creationdate

           OR ls_db_request-created_at <>
                is_request-creationtime.

          RETURN.

        ENDIF.

        "Validate unchanged persisted JSON

        SELECT SINGLE einv_json
          FROM ztsd_einv_json
          WHERE bukrs    = @is_request-companycode
            AND docno    = @is_request-accountingdocument
            AND doc_year = @is_request-fiscalyear
            AND doc_type = @is_request-documenttype
          INTO @DATA(lv_db_json).

        IF sy-subrc <> 0
           OR lv_db_json IS INITIAL
           OR lv_db_json <> iv_json.

          RETURN.

        ENDIF.

        rv_allowed = abap_true.

      WHEN OTHERS.

        rv_allowed = abap_false.

    ENDCASE.

    "==================================================
    " Read-only validation method
    "
    " No database modification
    " No COMMIT
    " No ROLLBACK
    " No HTTP execution
    "==================================================

  ENDMETHOD.


  METHOD validate_supply_payload.

    DATA:
      lv_expected_supply TYPE string,
      lv_country         TYPE string,
      lv_pos             TYPE string,

      lv_total_base      TYPE zcl_einv_rcm=>ty_amount,
      lv_total_cgst      TYPE zcl_einv_rcm=>ty_amount,
      lv_total_sgst      TYPE zcl_einv_rcm=>ty_amount,
      lv_total_igst      TYPE zcl_einv_rcm=>ty_amount.

    CLEAR rv_error.

    "==================================================
    " STEP 01 - Validate source supplier
    "==================================================

    IF is_header-supplier IS INITIAL

       OR is_header-suppliercount <> 1

       OR is_header-isunregistered <> abap_true.

      rv_error =
        'Unique unregistered supplier is required.'.

      RETURN.

    ENDIF.

    IF is_header-suppliergstin IS NOT INITIAL
       AND is_header-suppliergstin <> 'URP'.

      rv_error =
        'Registered supplier is not eligible.'.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 02 - Determine supplier country
    "==================================================

    SELECT country
      FROM i_supplier
      WHERE supplier = @is_header-supplier
      INTO TABLE @DATA(lt_country)
    OPTIONS PRIVILEGED ACCESS.

    IF lines( lt_country ) <> 1.

      rv_error =
        'Supplier country missing or ambiguous.'.

      RETURN.

    ENDIF.

    lv_country =
      CONV string( lt_country[ 1 ]-country ).

    CONDENSE lv_country.

    TRANSLATE lv_country TO UPPER CASE.

    IF strlen( lv_country ) <> 2
       OR lv_country CN 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'.

      rv_error =
        'Invalid supplier country code.'.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 03 - Determine expected supply type
    "==================================================

    IF lv_country = 'IN'.

      lv_expected_supply = 'RCMDOM'.

    ELSE.

      lv_expected_supply = 'RCMIMP'.

    ENDIF.

    "==================================================
    " STEP 04 - Common transaction validation
    "==================================================

    IF is_payload-version <> '1.1'

   OR is_payload-trandtls-taxsch <> 'GST'

   OR is_payload-trandtls-regrev <> 'Y'

   OR is_payload-trandtls-igstonintra <> 'N'

   OR ( is_header-einvoicedocumenttype <> 'INV'
        AND is_header-einvoicedocumenttype <> 'CRN' )

   OR is_payload-docdtls-typ <>
        is_header-einvoicedocumenttype.

      rv_error =
        'Invalid common RCM transaction attributes.'.

      RETURN.

    ENDIF.

    IF is_payload-trandtls-suptyp <> lv_expected_supply.

      rv_error =
        |Supply type mismatch. | &&
        |Expected: { lv_expected_supply }, | &&
        |Actual: { is_payload-trandtls-suptyp }.|.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 05 - Common seller validation
    "==================================================

    IF is_payload-sellerdtls-gstin <> 'URP'

       OR is_payload-sellerdtls-lglnm IS INITIAL

       OR is_payload-sellerdtls-addr1 IS INITIAL

       OR is_payload-sellerdtls-loc IS INITIAL.

      rv_error =
        'Invalid or incomplete seller details.'.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 06 - Recipient state and POS validation
    "==================================================

    IF strlen( is_payload-buyerdtls-gstin ) <> 15.

      rv_error =
        'Invalid recipient GSTIN.'.

      RETURN.

    ENDIF.

    lv_pos = is_payload-buyerdtls-gstin+0(2).

    IF lv_pos CN '0123456789'

       OR lv_pos = '00'

       OR lv_pos = '96'

       OR is_payload-buyerdtls-pos <> lv_pos

       OR is_payload-buyerdtls-stcd <> lv_pos.

      rv_error =
        'Recipient GSTIN/state/POS mismatch.'.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 07 - Supply-specific seller validation
    "==================================================

    CASE lv_expected_supply.

      WHEN 'RCMDOM'.

        IF strlen( is_payload-sellerdtls-stcd ) <> 2

           OR is_payload-sellerdtls-stcd
                CN '0123456789'

           OR is_payload-sellerdtls-stcd = '00'

           OR is_payload-sellerdtls-stcd = '96'

           OR is_payload-sellerdtls-pin < 100000

           OR is_payload-sellerdtls-pin > 999999.

          rv_error =
            'Invalid domestic seller state or PIN.'.

          RETURN.

        ENDIF.

      WHEN 'RCMIMP'.

        IF is_payload-sellerdtls-stcd <> '96'

           OR is_payload-sellerdtls-pin <> 999999.

          rv_error =
            'Invalid foreign seller state or PIN.'.

          RETURN.

        ENDIF.

    ENDCASE.

    "==================================================
    " STEP 08 - Validate item availability
    "==================================================

    IF is_payload-itemlist IS INITIAL.

      rv_error =
        'RCM payload does not contain taxable items.'.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 09 - Validate each taxable item
    "==================================================

    LOOP AT is_payload-itemlist INTO DATA(ls_item).

      IF ls_item-assamt <= 0

         OR ls_item-gstrt <= 0

         OR ls_item-cgstamt < 0

         OR ls_item-sgstamt < 0

         OR ls_item-igstamt < 0.

        rv_error =
          |Item { ls_item-slno }: Invalid taxable value or tax.|.

        RETURN.

      ENDIF.

      CASE lv_expected_supply.

        WHEN 'RCMIMP'.

          "Import of services only

          IF ls_item-isservc <> 'Y'

             OR ls_item-hsncd NP '99*'.

            rv_error =
              |Item { ls_item-slno }: | &&
              |RCMIMP requires service SAC.|.

            RETURN.

          ENDIF.

          "Validate country mapping

          IF ls_item-orgcntry <> lv_country.

            rv_error =
              |Item { ls_item-slno }: | &&
              |Country of origin mismatch.|.

            RETURN.

          ENDIF.

          "RCMIMP requires IGST only

          IF ls_item-cgstamt <> 0

             OR ls_item-sgstamt <> 0

             OR ls_item-igstamt <= 0.

            rv_error =
              |Item { ls_item-slno }: | &&
              |RCMIMP requires IGST only.|.

            RETURN.

          ENDIF.

        WHEN 'RCMDOM'.

          IF ls_item-orgcntry IS NOT INITIAL.

            rv_error =
              |Item { ls_item-slno }: | &&
              |Unexpected domestic origin country.|.

            RETURN.

          ENDIF.

          IF is_payload-sellerdtls-stcd = lv_pos.

            "Domestic intrastate

            IF ls_item-igstamt <> 0

               OR ls_item-cgstamt <= 0

               OR ls_item-sgstamt <= 0.

              rv_error =
                |Item { ls_item-slno }: | &&
                |Intrastate tax mismatch.|.

              RETURN.

            ENDIF.

          ELSE.

            "Domestic interstate

            IF ls_item-cgstamt <> 0

               OR ls_item-sgstamt <> 0

               OR ls_item-igstamt <= 0.

              rv_error =
                |Item { ls_item-slno }: | &&
                |Interstate tax mismatch.|.

              RETURN.

            ENDIF.

          ENDIF.

      ENDCASE.

      "Accumulate item amounts

      lv_total_base += ls_item-assamt.

      lv_total_cgst += ls_item-cgstamt.

      lv_total_sgst += ls_item-sgstamt.

      lv_total_igst += ls_item-igstamt.

    ENDLOOP.

    "==================================================
    " STEP 10 - Reconcile JSON header and item amounts
    "==================================================

    IF abs(
         lv_total_base -
         is_payload-valdtls-assval
       ) > zcl_einv_rcm=>gc_tolerance

       OR abs(
         lv_total_cgst -
         is_payload-valdtls-cgstval
       ) > zcl_einv_rcm=>gc_tolerance

       OR abs(
         lv_total_sgst -
         is_payload-valdtls-sgstval
       ) > zcl_einv_rcm=>gc_tolerance

       OR abs(
         lv_total_igst -
         is_payload-valdtls-igstval
       ) > zcl_einv_rcm=>gc_tolerance.

      rv_error =
        'JSON item totals do not match header totals.'.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 11 - Reconcile against posted SAP RCM taxes
    "==================================================

    DATA(lv_rcm_sign) = COND i(
      WHEN is_header-einvoicedocumenttype = 'CRN'
      THEN 1
      ELSE -1
    ).

    IF is_header-rcmcgstamount * lv_rcm_sign < 0
       OR is_header-rcmsgstamount * lv_rcm_sign < 0
       OR is_header-rcmigstamount * lv_rcm_sign < 0.

      rv_error =
        'Header GST signs do not match E-Invoice classification.'.

      RETURN.

    ENDIF.

    IF abs(
         lv_total_cgst -
         is_header-rcmcgstamount * lv_rcm_sign
       ) > zcl_einv_rcm=>gc_tolerance

       OR abs(
         lv_total_sgst -
         is_header-rcmsgstamount * lv_rcm_sign
       ) > zcl_einv_rcm=>gc_tolerance

       OR abs(
         lv_total_igst -
         is_header-rcmigstamount * lv_rcm_sign
       ) > zcl_einv_rcm=>gc_tolerance.

      rv_error =
        'JSON taxes do not reconcile with SAP posting.'.

      RETURN.

    ENDIF.

    "==================================================
    " STEP 12 - Successful validation
    "
    " Initial error message means validation passed.
    "==================================================

    CLEAR rv_error.

  ENDMETHOD.

  METHOD is_live_document_allowed.

    rv_allowed = xsdbool(
      ( sy-sysid = 'ELN' OR sy-sysid = 'FYU' )
      AND sy-mandt = '100'
      AND im_bukrs IS NOT INITIAL
      AND im_bukrs <> 'TST0'
      AND im_docno IS NOT INITIAL
      AND im_docno <> '0000000000'
      AND im_year IS NOT INITIAL
      AND is_productive_document_type(
            iv_document_type = im_type
          ) = abap_true
    ).

  ENDMETHOD.

ENDCLASS.
