CLASS zrap100_cl_eml_999 DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC .

  PUBLIC SECTION.
    INTERFACES if_oo_adt_classrun .
  PROTECTED SECTION.
  PRIVATE SECTION.
    CONSTANTS:
      c_is_draft  TYPE if_abap_behv=>t_xflag VALUE if_abap_behv=>mk-on,  "draft: '01'
      c_is_active TYPE if_abap_behv=>t_xflag VALUE if_abap_behv=>mk-off. "active: '00'

    CLASS-DATA:
      gv_travel_id      TYPE /dmo/travel_id,        "travel id
      gv_instance_state TYPE if_abap_behv=>t_xflag, "instance state (draft or active)
      go_console_output TYPE REF TO if_oo_adt_classrun_out.

    METHODS:
      read_travel,
      update_travel,
      create_travel,
      delete_travel,
      activate_travel_draft,
      discard_travel_draft.
ENDCLASS.



CLASS zrap100_cl_eml_999 IMPLEMENTATION.


  METHOD if_oo_adt_classrun~main.
    """"""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""
    " [Legende for operation execution]
    "  READ: 1 | UPDATE: 2 | CREATE: 3 | DELETE: 4 |
    "  ACTIVATE draft: 5 | DISCARD draft: 6 | ALL: 55
    """"""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""
    "set console output instance
    go_console_output = out.

    "specify the operation to be executed
    DATA(lv_execute) = 6.

    "READ a Travel BO entity instance
    IF lv_execute = 1 OR lv_execute = 55.
      gv_travel_id      = '00000005'.
      gv_instance_state = c_is_active.
      read_travel( ).
    ENDIF.

    "UPDATE a Travel BO entity instance
    IF lv_execute = 2 OR lv_execute = 55.
      gv_travel_id      = '00000005'.
      gv_instance_state = c_is_active.
      update_travel( ).
    ENDIF.

    "CREATE a Travel BO entity instance
    IF lv_execute = 3 OR lv_execute = 55.
      gv_instance_state = c_is_active.
      create_travel( ).
    ENDIF.

    "DELETE a Travel BO entity instance
    IF lv_execute = 4 OR lv_execute = 55.
      gv_travel_id      = '00004378'.
      gv_instance_state = c_is_draft.
      delete_travel( ).
    ENDIF.

    "ACTIVATE a draft Travel BO entity instance
    IF lv_execute = 5 OR lv_execute = 55.
      gv_travel_id      = '00004378'.
      activate_travel_draft( ).
    ENDIF.

    "DISCARD a draft Travel BO entity instance
    IF lv_execute = 6 OR lv_execute = 55.
      gv_travel_id      = '00004380'.
      discard_travel_draft( ).
    ENDIF.
  ENDMETHOD.

  METHOD activate_travel_draft.
    """"""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""
    " Exercise 9.6: Activate a draft travel BO entity instance
    """"""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""

    "activate travel instance in the transactional buffer
    MODIFY ENTITIES OF ZRAP100_R_TravelTP_999
      ENTITY Travel
        EXECUTE Activate FROM
        VALUE #( ( %cid = 'activate_draft_travel'  %key-TravelID = gv_travel_id ) )
     MAPPED DATA(mapped)
     FAILED DATA(ls_failed)
     REPORTED DATA(ls_reported).

    "persist changes
    COMMIT ENTITIES
      RESPONSE OF ZRAP100_R_TravelTP_999
      FAILED DATA(failed_commit)
      REPORTED DATA(reported_commit).

    "console output
    go_console_output->write( |Exercise 9.6: ACTIVATE a draft Travel BO entity instance | ).
    go_console_output->write( |- TravelID = { gv_travel_id } | ).
    IF ls_failed IS NOT INITIAL.
      go_console_output->write( |- Cause for failed activate: { ls_failed-travel[ 1 ]-%fail-cause } | ).
    ELSEIF failed_commit IS NOT INITIAL.
      go_console_output->write( |- Cause for failed commit: { failed_commit-travel[ 1 ]-%fail-cause } | ).
    ENDIF.
    go_console_output->write( |--------------------------------------------- | ).
  ENDMETHOD.

  METHOD create_travel.
    """"""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""
    " Exercise 9.4: Create a travel BO entity instance
    """"""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""
    "create in the transactional buffer
    MODIFY ENTITIES OF ZRAP100_R_TravelTP_999
      ENTITY travel
        CREATE FIELDS ( CustomerID AgencyID BeginDate EndDate Description )
          WITH VALUE #( ( %cid        = 'create_travel'
                          %is_draft   = gv_instance_state
                          CustomerID  = '15'
                          AgencyID    = '070042'
                          BeginDate   = cl_abap_context_info=>get_system_date( )
                          EndDate     = cl_abap_context_info=>get_system_date( ) + 10
                          Description = | ABAP DevDays { cl_abap_context_info=>get_system_time(  ) } |
                      ) )

     "execute action `rejectTravel`
        ENTITY travel
        EXECUTE rejectTravel
        FROM VALUE #( ( %cid_ref = 'create_travel' %is_draft = gv_instance_state ) )

      MAPPED DATA(ls_mapped)
      FAILED DATA(ls_failed)
      REPORTED DATA(ls_reported).

    "persist changes
    COMMIT ENTITIES
      RESPONSE OF ZRAP100_R_TravelTP_999
      FAILED DATA(ls_failed_commit)
      REPORTED DATA(ls_reported_commit).

    "console output
    go_console_output->write( |Exercise 9.4: CREATE a new Travel BO entity instance| ).
    go_console_output->write( ls_mapped-travel ).
    IF ls_failed IS NOT INITIAL.
      go_console_output->write( |- Cause for failed create: { ls_failed-travel[ 1 ]-%fail-cause } | ).
    ELSEIF ls_failed_commit IS NOT INITIAL.
      go_console_output->write( |- Cause for failed commit: { ls_failed_commit-travel[ 1 ]-%fail-cause } | ).
    ENDIF.
    go_console_output->write( |--------------------------------------------- | ).
  ENDMETHOD.

  METHOD delete_travel.
    """"""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""
    " Exercise 9.5: Delete a travel BO entity instance
    """"""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""
    "delete in the transactional buffer
    MODIFY ENTITIES OF ZRAP100_R_TravelTP_999
      ENTITY travel
        DELETE FROM
          VALUE
             #( ( TravelID = gv_travel_id  %is_draft   = gv_instance_state ) )
     FAILED DATA(ls_failed)
     REPORTED DATA(ls_reported).

    "persist changes
    COMMIT ENTITIES
      RESPONSE OF ZRAP100_R_TravelTP_999
      FAILED     DATA(ls_failed_commit)
      REPORTED   DATA(ls_reported_commit).

    "console output
    go_console_output->write( |Exercise 9.5: DELETE a Travel BO entity instance | ).
    go_console_output->write( |- TravelID = { gv_travel_id } | ).
    IF ls_failed IS NOT INITIAL.
      go_console_output->write( |- Cause for failed delete: { ls_failed-travel[ 1 ]-%fail-cause } | ).
    ELSEIF ls_failed_commit IS NOT INITIAL.
      go_console_output->write( |- Cause for failed commit: { ls_failed_commit-travel[ 1 ]-%fail-cause } | ).
    ENDIF.
    go_console_output->write( |--------------------------------------------- | ).
  ENDMETHOD.

  METHOD discard_travel_draft.
    """"""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""
    " Exercise 9.7: Discard a draft travel BO entity instance
    """"""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""
    "activate travel instance in the transactional buffer
    MODIFY ENTITIES OF ZRAP100_R_TravelTP_999
      ENTITY Travel
        EXECUTE Discard FROM
        VALUE #( ( %key-TravelID = gv_travel_id ) )
     MAPPED DATA(mapped)
     FAILED DATA(failed)
     REPORTED DATA(reported).

    "persist changes
    COMMIT ENTITIES
      RESPONSE OF ZRAP100_R_TravelTP_999
      FAILED DATA(failed_commit)
      REPORTED DATA(reported_commit).

    "console output
    go_console_output->write( |Exercise 9.7: DISCARD a draft Travel BO entity instance | ).
    go_console_output->write( |- TravelID = { gv_travel_id } | ).
    IF failed IS NOT INITIAL.
      go_console_output->write( |- Cause for failed discard: { failed-travel[ 1 ]-%fail-cause } | ).
    ELSEIF failed_commit IS NOT INITIAL.
      go_console_output->write( |- Cause for failed commit: { failed_commit-travel[ 1 ]-%fail-cause } | ).
    ENDIF.
    go_console_output->write( |--------------------------------------------- | ).
  ENDMETHOD.

  METHOD read_travel.
    """"""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""
    " Exercise 9.2: Read a travel BO entity instance
    """"""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""
    "declare internal table using derived type
    DATA lt_travels TYPE TABLE FOR READ IMPORT ZRAP100_R_TravelTP_999.

    "fill in data for READ request
    lt_travels = VALUE #( ( TravelID = gv_travel_id  %is_draft = gv_instance_state ) ).

    "read from transactional buffer
    READ ENTITIES OF ZRAP100_R_TravelTP_999
      ENTITY Travel
        ALL FIELDS
*        FIELDS ( AgencyID CustomerID BeginDate Description )
        WITH lt_travels
    RESULT DATA(lt_travels_read)
    FAILED DATA(ls_failed)
    REPORTED DATA(ls_reported).

    "console output
    go_console_output->write( |Exercise 9.2: READ a Travel BO entity instance | ).
    go_console_output->write( lt_travels_read ).
    IF ls_failed IS NOT INITIAL.
      go_console_output->write( |- Cause for failed read = { ls_failed-travel[ 1 ]-%fail-cause } | ).
    ENDIF.
    go_console_output->write( |--------------------------------------------- | ).

  ENDMETHOD.

  METHOD update_travel.
    """""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""
    " Exercise 9.3: Update a travel BO entity instance
    """""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""
    "update the transactional buffer
    MODIFY ENTITIES OF ZRAP100_R_TravelTP_999
      ENTITY Travel
        UPDATE FIELDS ( Description )
          WITH VALUE #( ( %is_draft   = gv_instance_state
                          TravelID    = gv_travel_id
                          Description = |Vacation { cl_abap_context_info=>get_system_time( ) } |
                      ) )
      FAILED DATA(ls_failed)
      REPORTED DATA(ls_reported).

    "console output
    go_console_output->write( |Exercise 9.3: UPDATE a Travel BO entity instance| ).
    go_console_output->write( |- TravelID = { gv_travel_id } / Description was updated | ).
    IF ls_failed IS NOT INITIAL.
      go_console_output->write( |- Cause for failed update = { ls_failed-travel[ 1 ]-%fail-cause } | ).
    ELSE.
      "persist the transactional buffer
      COMMIT ENTITIES
        RESPONSE OF ZRAP100_R_TravelTP_999
        FAILED DATA(ls_failed_commit)
        REPORTED DATA(ls_reported_commit).
      IF ls_failed_commit IS NOT INITIAL.
        go_console_output->write( |- Cause for failed commit = { ls_failed_commit-travel[ 1 ]-%fail-cause } | ).
      ENDIF.
    ENDIF.
    go_console_output->write( |--------------------------------------------- | ).
  ENDMETHOD.

ENDCLASS.
