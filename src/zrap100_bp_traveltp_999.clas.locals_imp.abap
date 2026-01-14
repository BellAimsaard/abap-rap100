CLASS lhc_zrap100_r_traveltp_999 DEFINITION INHERITING FROM cl_abap_behavior_handler.
  PRIVATE SECTION.
    CONSTANTS:
      BEGIN OF travel_status,
        open     TYPE c LENGTH 1 VALUE 'O', "Open
        accepted TYPE c LENGTH 1 VALUE 'A', "Accepted
        rejected TYPE c LENGTH 1 VALUE 'X', "Rejected
      END OF travel_status.
    METHODS:
      get_global_authorizations FOR GLOBAL AUTHORIZATION
        IMPORTING
        REQUEST requested_authorizations FOR Travel
        RESULT result,
      earlynumbering_create FOR NUMBERING
        IMPORTING entities FOR CREATE Travel,
      setStatusToOpen FOR DETERMINE ON MODIFY
        IMPORTING keys FOR Travel~setStatusToOpen,
      validateCustomer FOR VALIDATE ON SAVE
        IMPORTING keys FOR Travel~validateCustomer,
      validateDates FOR VALIDATE ON SAVE
        IMPORTING keys FOR Travel~validateDates,
      deductDiscount FOR MODIFY
        IMPORTING keys FOR ACTION Travel~deductDiscount RESULT result,
      copyTravel FOR MODIFY
        IMPORTING keys FOR ACTION Travel~copyTravel,
      acceptTravel FOR MODIFY
        IMPORTING keys FOR ACTION Travel~acceptTravel RESULT result,
      rejectTravel FOR MODIFY
        IMPORTING keys FOR ACTION Travel~rejectTravel RESULT result,
      get_instance_features FOR INSTANCE FEATURES
        IMPORTING keys REQUEST requested_features FOR Travel RESULT result.
ENDCLASS.

CLASS lhc_zrap100_r_traveltp_999 IMPLEMENTATION.
  METHOD get_global_authorizations.
  ENDMETHOD.
  METHOD earlynumbering_create.
    DATA:
      entity           TYPE STRUCTURE FOR CREATE ZRAP100_R_TravelTP_999,
      travel_id_max    TYPE /dmo/travel_id,
      " change to abap_false if you get the ABAP Runtime error 'BEHAVIOR_ILLEGAL_STATEMENT'
      use_number_range TYPE abap_bool VALUE abap_true.

    "Ensure Travel ID is not set yet (idempotent)- must be checked when BO is draft-enabled
    LOOP AT entities INTO entity WHERE TravelID IS NOT INITIAL.
      APPEND CORRESPONDING #( entity ) TO mapped-travel.
    ENDLOOP.

    DATA(entities_wo_travelid) = entities.
    "Remove the entries with an existing Travel ID
    DELETE entities_wo_travelid WHERE TravelID IS NOT INITIAL.


    IF use_number_range = abap_true.
      "Get numbers
      TRY.
          cl_numberrange_runtime=>number_get(
            EXPORTING
              nr_range_nr       = '01'
              object            = '/DMO/TRV_M'
              quantity          = CONV #( lines( entities_wo_travelid ) )
            IMPORTING
              number            = DATA(number_range_key)
              returncode        = DATA(number_range_return_code)
              returned_quantity = DATA(number_range_returned_quantity)
          ).
        CATCH cx_number_ranges INTO DATA(lx_number_ranges).
          LOOP AT entities_wo_travelid INTO entity.
            APPEND VALUE #(  %cid      = entity-%cid
                             %key      = entity-%key
                             %is_draft = entity-%is_draft
                             %msg      = lx_number_ranges
                          ) TO reported-travel.
            APPEND VALUE #(  %cid      = entity-%cid
                             %key      = entity-%key
                             %is_draft = entity-%is_draft
                          ) TO failed-travel.
          ENDLOOP.
          EXIT.
      ENDTRY.

      "determine the first free travel ID from the number range
      travel_id_max = number_range_key - number_range_returned_quantity.
    ELSE.
      "determine the first free travel ID without number range
      "Get max travel ID from active table
      SELECT SINGLE FROM zrap100_atrav999 FIELDS MAX( travel_id ) AS travelID INTO @travel_id_max.
      "Get max travel ID from draft table
      SELECT SINGLE FROM zrap100_dtrav999 FIELDS MAX( travelid ) INTO @DATA(max_travelid_draft).
      IF max_travelid_draft > travel_id_max.
        travel_id_max = max_travelid_draft.
      ENDIF.
    ENDIF.

    "Set Travel ID for new instances w/o ID
    LOOP AT entities_wo_travelid INTO entity.
      travel_id_max += 1.
      entity-TravelID = travel_id_max.

      APPEND VALUE #( %cid      = entity-%cid
                      %key      = entity-%key
                      %is_draft = entity-%is_draft
                    ) TO mapped-travel.
    ENDLOOP.
  ENDMETHOD.

  METHOD setStatusToOpen.
    "Read travel instances of the transferred keys
    READ ENTITIES OF ZRAP100_R_TravelTP_999 IN LOCAL MODE
     ENTITY Travel
       FIELDS ( OverallStatus )
       WITH CORRESPONDING #( keys )
     RESULT DATA(travels)
     FAILED DATA(read_failed).

    "If overall travel status is already set, do nothing, i.e. remove such instances
    DELETE travels WHERE OverallStatus IS NOT INITIAL.
    CHECK travels IS NOT INITIAL.

    "else set overall travel status to open ('O')
    MODIFY ENTITIES OF ZRAP100_R_TravelTP_999 IN LOCAL MODE
      ENTITY Travel
        UPDATE FIELDS ( OverallStatus )
        WITH VALUE #( FOR travel IN travels ( %tky          = travel-%tky
                                              OverallStatus = travel_status-open ) )
    REPORTED DATA(update_reported).

    "Set the changing parameter
    reported = CORRESPONDING #( DEEP update_reported ).
  ENDMETHOD.

  METHOD validateCustomer.
    "read relevant travel instance data
    READ ENTITIES OF ZRAP100_R_TravelTP_999 IN LOCAL MODE
    ENTITY Travel
     FIELDS ( CustomerID )
     WITH CORRESPONDING #( keys )
    RESULT DATA(travels).

    DATA customers TYPE SORTED TABLE OF /dmo/customer WITH UNIQUE KEY customer_id.

    "optimization of DB select: extract distinct non-initial customer IDs
    customers = CORRESPONDING #( travels DISCARDING DUPLICATES MAPPING customer_id = customerID EXCEPT * ).
    DELETE customers WHERE customer_id IS INITIAL.
    IF customers IS NOT INITIAL.

      "check if customer ID exists
      SELECT FROM /dmo/customer FIELDS customer_id
                                FOR ALL ENTRIES IN @customers
                                WHERE customer_id = @customers-customer_id
        INTO TABLE @DATA(valid_customers).
    ENDIF.

    "raise msg for non existing and initial customer id
    LOOP AT travels INTO DATA(travel).

      APPEND VALUE #(  %tky                 = travel-%tky
                       %state_area          = 'VALIDATE_CUSTOMER'
                     ) TO reported-travel.

      IF travel-CustomerID IS  INITIAL.
        APPEND VALUE #( %tky = travel-%tky ) TO failed-travel.

        APPEND VALUE #( %tky                = travel-%tky
                        %state_area         = 'VALIDATE_CUSTOMER'
                        %msg                = NEW /dmo/cm_flight_messages(
                                                                textid   = /dmo/cm_flight_messages=>enter_customer_id
                                                                severity = if_abap_behv_message=>severity-error )
                        %element-CustomerID = if_abap_behv=>mk-on
                      ) TO reported-travel.

      ELSEIF travel-CustomerID IS NOT INITIAL AND NOT line_exists( valid_customers[ customer_id = travel-CustomerID ] ).
        APPEND VALUE #(  %tky = travel-%tky ) TO failed-travel.

        APPEND VALUE #(  %tky                = travel-%tky
                         %state_area         = 'VALIDATE_CUSTOMER'
                         %msg                = NEW /dmo/cm_flight_messages(
                                                                customer_id = travel-customerid
                                                                textid      = /dmo/cm_flight_messages=>customer_unkown
                                                                severity    = if_abap_behv_message=>severity-error )
                         %element-CustomerID = if_abap_behv=>mk-on
                      ) TO reported-travel.
      ENDIF.

    ENDLOOP.
  ENDMETHOD.

  METHOD validateDates.
    READ ENTITIES OF ZRAP100_R_TravelTP_999 IN LOCAL MODE
    ENTITY Travel
      FIELDS (  BeginDate EndDate TravelID )
      WITH CORRESPONDING #( keys )
    RESULT DATA(travels).

    LOOP AT travels INTO DATA(travel).

      APPEND VALUE #(  %tky               = travel-%tky
                       %state_area        = 'VALIDATE_DATES' ) TO reported-travel.

      IF travel-BeginDate IS INITIAL.
        APPEND VALUE #( %tky = travel-%tky ) TO failed-travel.

        APPEND VALUE #( %tky               = travel-%tky
                        %state_area        = 'VALIDATE_DATES'
                         %msg              = NEW /dmo/cm_flight_messages(
                                                                textid   = /dmo/cm_flight_messages=>enter_begin_date
                                                                severity = if_abap_behv_message=>severity-error )
                        %element-BeginDate = if_abap_behv=>mk-on ) TO reported-travel.
      ENDIF.
      IF travel-BeginDate < cl_abap_context_info=>get_system_date( ) AND travel-BeginDate IS NOT INITIAL.
        APPEND VALUE #( %tky               = travel-%tky ) TO failed-travel.

        APPEND VALUE #( %tky               = travel-%tky
                        %state_area        = 'VALIDATE_DATES'
                         %msg              = NEW /dmo/cm_flight_messages(
                                                                begin_date = travel-BeginDate
                                                                textid     = /dmo/cm_flight_messages=>begin_date_on_or_bef_sysdate
                                                                severity   = if_abap_behv_message=>severity-error )
                        %element-BeginDate = if_abap_behv=>mk-on ) TO reported-travel.
      ENDIF.
      IF travel-EndDate IS INITIAL.
        APPEND VALUE #( %tky = travel-%tky ) TO failed-travel.

        APPEND VALUE #( %tky               = travel-%tky
                        %state_area        = 'VALIDATE_DATES'
                         %msg                = NEW /dmo/cm_flight_messages(
                                                                textid   = /dmo/cm_flight_messages=>enter_end_date
                                                                severity = if_abap_behv_message=>severity-error )
                        %element-EndDate   = if_abap_behv=>mk-on ) TO reported-travel.
      ENDIF.
      IF travel-EndDate < travel-BeginDate AND travel-BeginDate IS NOT INITIAL
                                           AND travel-EndDate IS NOT INITIAL.
        APPEND VALUE #( %tky = travel-%tky ) TO failed-travel.

        APPEND VALUE #( %tky               = travel-%tky
                        %state_area        = 'VALIDATE_DATES'
                        %msg               = NEW /dmo/cm_flight_messages(
                                                                textid     = /dmo/cm_flight_messages=>begin_date_bef_end_date
                                                                begin_date = travel-BeginDate
                                                                end_date   = travel-EndDate
                                                                severity   = if_abap_behv_message=>severity-error )
                        %element-BeginDate = if_abap_behv=>mk-on
                        %element-EndDate   = if_abap_behv=>mk-on ) TO reported-travel.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD deductDiscount.
    DATA: lt_travels_for_update TYPE TABLE FOR UPDATE ZRAP100_R_TravelTP_999,
          lv_reduced_fee        TYPE p LENGTH 8 DECIMALS 2.

    DATA(lt_keys_with_valid_discount) = keys.

    LOOP AT lt_keys_with_valid_discount ASSIGNING FIELD-SYMBOL(<ls_keys>)
       WHERE %param-discount_percent IS INITIAL OR %param-discount_percent > 100 OR %param-discount_percent <= 0.

      " report invalid discount value appropriately
      APPEND VALUE #( %tky = <ls_keys>-%tky ) TO failed-travel.

      APPEND VALUE #( %tky                       = <ls_keys>-%tky
                      %msg                       = NEW /dmo/cm_flight_messages(
                                                       textid = /dmo/cm_flight_messages=>discount_invalid
                                                       severity = if_abap_behv_message=>severity-error )
                      %element-TotalPrice        = if_abap_behv=>mk-on
                      %op-%action-deductDiscount = if_abap_behv=>mk-on
                    ) TO reported-travel.
      DELETE lt_keys_with_valid_discount.
    ENDLOOP.

    " check and go ahead with valid discount values
    CHECK lt_keys_with_valid_discount IS NOT INITIAL.

    " read relevant travel instance data (only booking fee)
    READ ENTITIES OF ZRAP100_R_TravelTP_999 IN LOCAL MODE
        ENTITY Travel
        FIELDS ( BookingFee )
        WITH CORRESPONDING #( lt_keys_with_valid_discount )
        RESULT DATA(lt_travels).

    LOOP AT lt_travels ASSIGNING FIELD-SYMBOL(<ls_travels>).
      DATA(lv_discount_percent) = lt_keys_with_valid_discount[  KEY draft %is_draft = <ls_travels>-%is_draft
                                                                          %key      = <ls_travels>-%key  ]-%param-discount_percent.

      lv_reduced_fee = <ls_travels>-BookingFee * ( 1 - ( lv_discount_percent / 100 ) ) .

      APPEND VALUE #( %tky         = <ls_travels>-%tky
                      BookingFee   = lv_reduced_fee
                    ) TO lt_travels_for_update.
    ENDLOOP.

    " update data with reduced fee
    MODIFY ENTITIES OF ZRAP100_R_TravelTP_999 IN LOCAL MODE
        ENTITY Travel
        UPDATE FIELDS ( BookingFee )
        WITH lt_travels_for_update.

    " read changed data for action result
    READ ENTITIES OF ZRAP100_R_TravelTP_999 IN LOCAL MODE
        ENTITY Travel
        ALL FIELDS WITH
        CORRESPONDING #( lt_travels )
        RESULT DATA(lt_travels_with_discount).

    " set action result
    result = VALUE #( FOR ls_travel IN lt_travels_with_discount ( %tky   = ls_travel-%tky
                                                                  %param = ls_travel ) ).

  ENDMETHOD.

  METHOD copyTravel.
    DATA:
     lt_travels       TYPE TABLE FOR CREATE zrap100_r_traveltp_999\\Travel.

    "%cid = Content ID
    " remove travel instances with initial %cid (i.e., not set by caller API)
    READ TABLE keys WITH KEY %cid = '' INTO DATA(ls_key_with_inital_cid).
    ASSERT ls_key_with_inital_cid IS INITIAL.

    " read the data from the travel instances to be copied
    READ ENTITIES OF zrap100_r_traveltp_999 IN LOCAL MODE
      ENTITY travel
       ALL FIELDS WITH CORRESPONDING #( keys )
    RESULT DATA(lt_travel_read_result)
    FAILED failed.


    LOOP AT lt_travel_read_result ASSIGNING FIELD-SYMBOL(<ls_travel_read_result>).
      " fill in travel container for creating new travel instance
      APPEND VALUE #( %cid      = keys[ KEY entity %key = <ls_travel_read_result>-%key ]-%cid
                      %is_draft = keys[ KEY entity %key = <ls_travel_read_result>-%key ]-%param-%is_draft
                      %data     = CORRESPONDING #(  <ls_travel_read_result> EXCEPT TravelID )
                   )
        TO lt_travels ASSIGNING FIELD-SYMBOL(<ls_travels>).

      " adjust the copied travel instance data
      "" BeginDate must be on or after system date
      <ls_travels>-BeginDate     = cl_abap_context_info=>get_system_date( ).
      "" EndDate must be after BeginDate
      <ls_travels>-EndDate       = cl_abap_context_info=>get_system_date( ) + 30.
      "" OverallStatus of new instances must be set to open ('O')
      <ls_travels>-OverallStatus = travel_status-open.
    ENDLOOP.

    " create new BO instance
    MODIFY ENTITIES OF zrap100_r_traveltp_999 IN LOCAL MODE
      ENTITY travel
        CREATE FIELDS ( AgencyID CustomerID BeginDate EndDate BookingFee
                        TotalPrice CurrencyCode OverallStatus Description )
          WITH lt_travels
      MAPPED DATA(ls_mapped_create).

    " set the new BO instances
    mapped-travel   =  ls_mapped_create-travel .
  ENDMETHOD.

  METHOD acceptTravel.
    DATA: lt_travel TYPE TABLE FOR UPDATE zrap100_r_traveltp_999.

    LOOP AT keys ASSIGNING FIELD-SYMBOL(<ls_keys>).
      APPEND INITIAL LINE TO lt_travel ASSIGNING FIELD-SYMBOL(<ls_travel>).
      <ls_travel>-%tky = <ls_keys>-%tky.
      <ls_travel>-OverallStatus = travel_status-accepted.
    ENDLOOP.

    " modify travel instance
    MODIFY ENTITIES OF zrap100_r_traveltp_999 IN LOCAL MODE
        ENTITY Travel
           UPDATE FIELDS ( OverallStatus )
           WITH lt_travel
    FAILED failed
    REPORTED reported.

    " read changed data for action result
    READ ENTITIES OF zrap100_r_traveltp_999 IN LOCAL MODE
      ENTITY Travel
        ALL FIELDS WITH
        CORRESPONDING #( keys )
      RESULT DATA(lt_travels).

    " set the action result parameter
    result = VALUE #( FOR ls_travel IN lt_travels ( %tky   = ls_travel-%tky
                                                    %param = ls_travel ) ).

  ENDMETHOD.

  METHOD rejectTravel.
    DATA: lt_travel TYPE TABLE FOR UPDATE zrap100_r_traveltp_999.

    LOOP AT keys ASSIGNING FIELD-SYMBOL(<ls_keys>).
      APPEND INITIAL LINE TO lt_travel ASSIGNING FIELD-SYMBOL(<ls_travel>).
      <ls_travel>-%tky = <ls_keys>-%tky.
      <ls_travel>-OverallStatus = travel_status-rejected.
    ENDLOOP.

    " modify travel instance
    MODIFY ENTITIES OF zrap100_r_traveltp_999 IN LOCAL MODE
        ENTITY Travel
           UPDATE FIELDS ( OverallStatus )
           WITH lt_travel
    FAILED failed
    REPORTED reported.

    " read changed data for action result
    READ ENTITIES OF zrap100_r_traveltp_999 IN LOCAL MODE
      ENTITY Travel
        ALL FIELDS WITH
        CORRESPONDING #( keys )
      RESULT DATA(lt_travels).

    " set the action result parameter
    result = VALUE #( FOR ls_travel IN lt_travels ( %tky   = ls_travel-%tky
                                                    %param = ls_travel ) ).
  ENDMETHOD.

  METHOD get_instance_features.
    " read relevant travel instance data
    READ ENTITIES OF ZRAP100_R_TravelTP_999 IN LOCAL MODE
      ENTITY travel
         FIELDS ( TravelID OverallStatus )
         WITH CORRESPONDING #( keys )
       RESULT DATA(lt_travels)
       FAILED failed.


    " evaluate the conditions, set the operation state, and set result parameter
    result = VALUE #( FOR ls_travels IN lt_travels
                       ( %tky                   = ls_travels-%tky

                         %features-%update      = COND #( WHEN ls_travels-OverallStatus = travel_status-accepted
                                                               AND ls_travels-%is_draft = if_abap_behv=>mk-off
                                                          THEN if_abap_behv=>fc-o-disabled ELSE if_abap_behv=>fc-o-enabled   )
                         %features-%delete      = COND #( WHEN ls_travels-OverallStatus = travel_status-open
                                                          THEN if_abap_behv=>fc-o-enabled ELSE if_abap_behv=>fc-o-disabled   )
                         %action-Edit           = COND #( WHEN ls_travels-OverallStatus = travel_status-accepted
                                                            THEN if_abap_behv=>fc-o-disabled ELSE if_abap_behv=>fc-o-enabled   )
                         %action-acceptTravel   = COND #( WHEN ls_travels-OverallStatus = travel_status-accepted
                                                            THEN if_abap_behv=>fc-o-disabled ELSE if_abap_behv=>fc-o-enabled   )
                         %action-rejectTravel   = COND #( WHEN ls_travels-OverallStatus = travel_status-rejected
                                                            THEN if_abap_behv=>fc-o-disabled ELSE if_abap_behv=>fc-o-enabled   )
                         %action-deductDiscount = COND #( WHEN ls_travels-OverallStatus = travel_status-open
                                                            THEN if_abap_behv=>fc-o-enabled ELSE if_abap_behv=>fc-o-disabled   )

                      ) ).
  ENDMETHOD.

ENDCLASS.
