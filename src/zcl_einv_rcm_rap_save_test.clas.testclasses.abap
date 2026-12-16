
CLASS ltc_rap_save DEFINITION
  FINAL
  FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.

  PRIVATE SECTION.

    CLASS-DATA go_cds
      TYPE REF TO if_cds_test_environment.

    CONSTANTS:

      gc_bukrs TYPE bukrs
        VALUE 'TST0',

      gc_docno TYPE zei_j_1ig_docno
        VALUE '9999999999',

      gc_probe TYPE zei_j_1ig_docno
        VALUE '9999999998',

      gc_year  TYPE gjahr
        VALUE '2099',

      gc_type  TYPE zei_invrefnum-doc_type
        VALUE 'RE',

      gc_json  TYPE string
        VALUE '{"simulation":true}'.


    CLASS-METHODS:
      class_setup,
      class_teardown.


    METHODS:
      setup,
      teardown,
      test_isolation FOR TESTING.

    "Not enabled for automatic execution yet
    METHODS test_managed_save FOR TESTING.


    METHODS verify_isolation
      RETURNING VALUE(rv_valid) TYPE abap_bool.


ENDCLASS.



CLASS ltc_rap_save IMPLEMENTATION.


  METHOD class_setup.

    "==================================================
    " Isolate both managed RAP entities
    "==================================================

    go_cds =
      cl_cds_test_environment=>create_for_multiple_cds(

        VALUE #(

          ( i_for_entity = 'ZI_EINV_RCM_REQ' )

          ( i_for_entity = 'ZI_EINV_RCM_REQ_PAYLOAD' )

        )

      ).

    go_cds->enable_double_redirection( ).

  ENDMETHOD.



  METHOD class_teardown.

    IF go_cds IS BOUND.

      go_cds->destroy( ).

      CLEAR go_cds.

    ENDIF.

  ENDMETHOD.



  METHOD setup.

    cl_abap_unit_assert=>assert_bound(
      act = go_cds
    ).

    go_cds->clear_doubles( ).

  ENDMETHOD.



  METHOD teardown.

    ROLLBACK ENTITIES.

    IF go_cds IS BOUND.

      go_cds->clear_doubles( ).

    ENDIF.

  ENDMETHOD.



  METHOD verify_isolation.

    DATA:

      lt_request TYPE STANDARD TABLE OF
        zteinv_rcm_req WITH EMPTY KEY,

      lt_json    TYPE STANDARD TABLE OF
        ztsd_einv_json WITH EMPTY KEY.

    rv_valid = abap_false.


    IF go_cds IS NOT BOUND.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 01 - Prepare synthetic request
    "
    " No actual accounting document is used.
    "==================================================

    lt_request = VALUE #(

      (

        client        = sy-mandt
        bukrs         = gc_bukrs
        docno         = gc_probe
        doc_year      = gc_year
        doc_type      = gc_type

        bupla         = 'TEST'
        gstin         = '27AACCM1261A1Z3'
        odn           = 'TST-RAP-0001'
        odn_date      = '20990101'

        proc_mode     = 'T'
        req_status    = 'SIMULATED'
        attempt_count = 0

        created_by    = 'MOCK_TEST'
        created_on    = '20990101'
        created_at    = '120000'

        changed_on    = '20990101'
        changed_at    = '120000'

      )

    ).


    "==================================================
    " STEP 02 - Prepare synthetic dependent payload
    "==================================================

    lt_json = VALUE #(

      (

        client    = sy-mandt
        bukrs     = gc_bukrs
        docno     = gc_probe
        doc_year  = gc_year
        doc_type  = gc_type

        erdat     = '20990101'
        uzeit     = '120000'
        einv_json = gc_json

      )

    ).


    "==================================================
    " STEP 03 - Insert exclusively into test doubles
    "==================================================

    go_cds->insert_test_data(
      lt_request
    ).

    go_cds->insert_test_data(
      lt_json
    ).


    "==================================================
    " STEP 04 - Verify SQL redirection
    "==================================================

    SELECT COUNT( * )

      FROM zteinv_rcm_req

      WHERE bukrs    = @gc_bukrs
        AND docno    = @gc_probe
        AND doc_year = @gc_year
        AND doc_type = @gc_type

      INTO @DATA(lv_request_count).


    SELECT COUNT( * )

      FROM ztsd_einv_json

      WHERE bukrs    = @gc_bukrs
        AND docno    = @gc_probe
        AND doc_year = @gc_year
        AND doc_type = @gc_type

      INTO @DATA(lv_json_count).


    IF lv_request_count <> 1
       OR lv_json_count <> 1.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 05 - Verify CDS redirection
    "==================================================

    SELECT COUNT( * )

      FROM zi_einv_rcm_req

      WHERE companycode        = @gc_bukrs
        AND accountingdocument = @gc_probe
        AND fiscalyear         = @gc_year
        AND documenttype       = @gc_type

      INTO @DATA(lv_cds_request).


    SELECT COUNT( * )

      FROM zi_einv_rcm_req_payload

      WHERE companycode        = @gc_bukrs
        AND accountingdocument = @gc_probe
        AND fiscalyear         = @gc_year
        AND documenttype       = @gc_type

      INTO @DATA(lv_cds_json).


    IF lv_cds_request <> 1
       OR lv_cds_json <> 1.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 06 - Clear test data
    "==================================================

    go_cds->clear_doubles( ).


    SELECT COUNT( * )

      FROM zteinv_rcm_req

      WHERE bukrs    = @gc_bukrs
        AND docno    = @gc_probe
        AND doc_year = @gc_year
        AND doc_type = @gc_type

      INTO @lv_request_count.


    SELECT COUNT( * )

      FROM ztsd_einv_json

      WHERE bukrs    = @gc_bukrs
        AND docno    = @gc_probe
        AND doc_year = @gc_year
        AND doc_type = @gc_type

      INTO @lv_json_count.


    rv_valid = xsdbool(

      lv_request_count = 0

      AND lv_json_count = 0

    ).


  ENDMETHOD.



  METHOD test_isolation.

    "==================================================
    " Active test - No COMMIT
    "==================================================

    cl_abap_unit_assert=>assert_equals(

      act = verify_isolation( )

      exp = abap_true

      msg = 'CDS test-double isolation failed.'

    ).

  ENDMETHOD.



  METHOD test_managed_save.

    "==================================================
    " Prepared integration test
    "
    " Not registered for automatic execution.
    " Requires explicit approval before enabling.
    "==================================================


    IF verify_isolation( ) <> abap_true.

      cl_abap_unit_assert=>fail(

        msg = 'Save test blocked: Isolation failed.'

      ).

      RETURN.

    ENDIF.


    "==================================================
    " STEP 01 - Deep-create isolated RAP request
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

          %cid = 'TEST_REQUEST_001'

          companycode        = gc_bukrs
          accountingdocument = gc_docno
          fiscalyear         = gc_year
          documenttype       = gc_type

          businessplace      = 'TEST'
          recipientgstin     = '27AACCM1261A1Z3'
          selfinvoicenumber  = 'TST-RAP-0002'
          selfinvoicedate    = '20990101'

          processingmode     = 'T'
          requeststatus      = 'SIMULATED'
          attemptcount       = 0

          createdby          = 'MOCK_TEST'
          creationdate       = '20990101'
          creationtime       = '120000'
          changeddate        = '20990101'
          changedtime        = '120000'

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

          %cid_ref = 'TEST_REQUEST_001'

          %target = VALUE #(

            (

              %cid = 'TEST_PAYLOAD_001'

              creationdate = '20990101'
              creationtime = '120000'
              jsonpayload  = gc_json

            )

          )

        )

      )

      MAPPED DATA(ls_mapped)

      FAILED DATA(ls_failed)

      REPORTED DATA(ls_reported).


    cl_abap_unit_assert=>assert_initial(

      act = ls_failed

      msg = 'Managed deep-create failed.'

    ).


    cl_abap_unit_assert=>assert_equals(

      act = lines( ls_mapped-rcmrequest )

      exp = 1

    ).


    cl_abap_unit_assert=>assert_equals(

      act = lines( ls_mapped-requestpayload )

      exp = 1

    ).


    IF ls_failed IS NOT INITIAL.

      ROLLBACK ENTITIES.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 02 - Execute actual RAP save sequence
    "
    " Intended exclusively for CDS test doubles.
    " This method must remain disabled until approved.
    "==================================================

    COMMIT ENTITIES

      RESPONSE OF zi_einv_rcm_req

      FAILED DATA(ls_save_failed)

      REPORTED DATA(ls_save_reported).


    DATA(lv_subrc) = sy-subrc.


    cl_abap_unit_assert=>assert_equals(

      act = lv_subrc

      exp = 0

      msg = 'Isolated managed save failed.'

    ).


    cl_abap_unit_assert=>assert_initial(

      act = ls_save_failed

    ).


    "==================================================
    " STEP 03 - Verify saved request in test double
    "==================================================

    SELECT SINGLE *

      FROM zteinv_rcm_req

      WHERE bukrs    = @gc_bukrs
        AND docno    = @gc_docno
        AND doc_year = @gc_year
        AND doc_type = @gc_type

      INTO @DATA(ls_saved_request).


    cl_abap_unit_assert=>assert_equals(

      act = sy-subrc

      exp = 0

      msg = 'Saved request not found.'

    ).


    cl_abap_unit_assert=>assert_equals(

      act = ls_saved_request-req_status

      exp = 'SIMULATED'

    ).


    cl_abap_unit_assert=>assert_equals(

      act = ls_saved_request-proc_mode

      exp = 'T'

    ).


    "==================================================
    " STEP 04 - Verify saved dependent JSON
    "==================================================

    SELECT SINGLE *

      FROM ztsd_einv_json

      WHERE bukrs    = @gc_bukrs
        AND docno    = @gc_docno
        AND doc_year = @gc_year
        AND doc_type = @gc_type

      INTO @DATA(ls_saved_json).


    cl_abap_unit_assert=>assert_equals(

      act = sy-subrc

      exp = 0

      msg = 'Saved dependent JSON not found.'

    ).


    cl_abap_unit_assert=>assert_equals(

      act = ls_saved_json-einv_json

      exp = gc_json

    ).


    "Test doubles are cleared during teardown.

  ENDMETHOD.


ENDCLASS.

