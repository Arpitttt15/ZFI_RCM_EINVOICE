
CLASS lhc_jsonstore DEFINITION
  INHERITING FROM cl_abap_behavior_handler.

  PRIVATE SECTION.

    METHODS precheck_create FOR PRECHECK
      IMPORTING entities FOR CREATE jsonstore.

    METHODS rejectlegacycreate FOR VALIDATE ON SAVE
      IMPORTING keys FOR jsonstore~rejectlegacycreate.

ENDCLASS.



CLASS lhc_jsonstore IMPLEMENTATION.


  METHOD precheck_create.

    LOOP AT entities INTO DATA(ls_entity).

      APPEND VALUE #(

        %cid = ls_entity-%cid

        %fail-cause =
          if_abap_behv=>cause-unspecific

        %create = if_abap_behv=>mk-on

      ) TO failed-jsonstore.


      APPEND VALUE #(

        %cid = ls_entity-%cid

        %create = if_abap_behv=>mk-on

        %msg = new_message_with_text(

          severity =
            if_abap_behv_message=>severity-error

          text =
            'Independent JSON creation is disabled.'

        )

      ) TO reported-jsonstore.

    ENDLOOP.

  ENDMETHOD.



  METHOD rejectlegacycreate.

    LOOP AT keys INTO DATA(ls_key).

      APPEND VALUE #(

        %tky = ls_key-%tky

      ) TO failed-jsonstore.


      APPEND VALUE #(

        %tky = ls_key-%tky

        %msg = new_message_with_text(

          severity =
            if_abap_behv_message=>severity-error

          text =
            'Independent JSON creation is disabled.'

        )

      ) TO reported-jsonstore.

    ENDLOOP.

  ENDMETHOD.


ENDCLASS.

