
CLASS zcl_einv_rcm_action_test DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.

    INTERFACES if_oo_adt_classrun.

ENDCLASS.



CLASS ZCL_EINV_RCM_ACTION_TEST IMPLEMENTATION.


  METHOD if_oo_adt_classrun~main.


    DATA:

      lv_success TYPE abap_bool,
      lv_message TYPE string.


    out->write(
      '=================================================='
    ).

    out->write(
      'RCM E-INVOICE - CREATE IRN ACTION TEST'
    ).

    out->write(
      'SIMULATION ONLY - NO ACTUAL IRN GENERATION'
    ).

    out->write(
      '=================================================='
    ).


    TRY.


        "==============================================
        " STEP 01 - Execute RAP CreateIRN action
        "==============================================

        MODIFY ENTITIES OF zi_billing_inv_rcm

          ENTITY rcminvoice

          EXECUTE createirn

          FROM VALUE #(

            (

              companycode     = '1000'

              billingdocument = '5100000040'

              fiscalyear      = '2026'

            )

          )

          FAILED DATA(ls_failed)

          REPORTED DATA(ls_reported).


        "==============================================
        " STEP 02 - Rollback RAP transaction
        "==============================================

        ROLLBACK ENTITIES.


        "==============================================
        " STEP 03 - Display action response
        "==============================================

        out->write(
          |Failed Count: { lines( ls_failed-rcminvoice ) }|
        ).

        out->write(
          |Reported Count: { lines( ls_reported-rcminvoice ) }|
        ).


        LOOP AT ls_reported-rcminvoice
          INTO DATA(ls_report).


          IF ls_report-%msg IS BOUND.


            lv_message =
              ls_report-%msg->if_message~get_text( ).


            out->write(
              |Message: { lv_message }|
            ).


            IF ls_report-%msg->m_severity =
      if_abap_behv_message=>severity-success

    AND lv_message CS 'SIMULATION ONLY:'.

              lv_success = abap_true.

            ENDIF.


          ENDIF.


        ENDLOOP.


        "==============================================
        " STEP 04 - Final result
        "==============================================

        IF ls_failed-rcminvoice IS INITIAL

           AND lv_success = abap_true.


          out->write(
            'CREATE IRN ACTION SIMULATION: SUCCESS'
          ).


        ELSE.


          out->write(
            'CREATE IRN ACTION SIMULATION: FAILED'
          ).


        ENDIF.


        out->write(
          'RAP transaction rolled back.'
        ).

        out->write(
          'No actual API POST executed.'
        ).

        out->write(
          'No actual IRN generated.'
        ).


      CATCH cx_root INTO DATA(lx_error).


        ROLLBACK ENTITIES.


        out->write(
          |Technical Error: { lx_error->get_text( ) }|
        ).


    ENDTRY.


    out->write(
      '=================================================='
    ).


  ENDMETHOD.
ENDCLASS.
