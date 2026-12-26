*&---------------------------------------------------------------------*
*& Report ZCOPY_ZPPLIS_TO_RF
*& Purpose: Copies Screen 9001/9002 and CUA from ZPP_P_ILS to
*&          ZPP_P_ILS_RF, adds an Execute button on Screen 9001, and
*&          generates the CUA & program load.
*&---------------------------------------------------------------------*
REPORT zcopy_zpplis_to_rf.

CONSTANTS: lc_src_prog TYPE progname VALUE 'ZPP_P_ILS',
           lc_tgt_prog TYPE progname VALUE 'ZPP_P_ILS_RF'.

START-OF-SELECTION.

  DATA: ls_header     TYPE rpy_dyhead,
        lt_containers TYPE dycatt_tab,
        lt_fields     TYPE dyfatc_tab,
        lt_flow       TYPE STANDARD TABLE OF rpy_dyflow,
        ls_btn        TYPE rpy_dyfatc,
        lv_line       TYPE i VALUE 4,
        lv_col        TYPE i VALUE 2,
        lv_max_l      TYPE i,
        lv_max_c      TYPE i.

  CALL FUNCTION 'RPY_DYNPRO_READ'
    EXPORTING
      progname             = lc_src_prog
      dynnr                = '9001'
    IMPORTING
      header               = ls_header
    TABLES
      containers           = lt_containers
      fields_to_containers = lt_fields
      flow_logic           = lt_flow
    EXCEPTIONS
      OTHERS               = 1.

  IF sy-subrc = 0.
    LOOP AT lt_fields INTO DATA(ls_f).
      IF ls_f-name = 'GS_HEADER-ZPRUEFLOS'.
        lv_line = ls_f-line + 2.
        lv_col  = ls_f-column.
      ENDIF.
    ENDLOOP.

    lv_max_l = ls_header-lines.
    lv_max_c = ls_header-columns.
    IF lv_max_l < lv_line + 2.
      ls_header-lines = lv_line + 2.
    ENDIF.
    IF lv_max_c < lv_col + 20.
      ls_header-columns = lv_col + 20.
    ENDIF.

    DELETE lt_fields WHERE name = 'BTN_EXEC'.
    CLEAR ls_btn.
    ls_btn-cont_type  = 'SCREEN'.
    ls_btn-cont_name  = 'SCREEN'.
    ls_btn-type       = 'PUSH'.
    ls_btn-name       = 'BTN_EXEC'.
    ls_btn-text       = 'Execute'.
    ls_btn-push_fcode = 'ENTER'.
    ls_btn-line       = lv_line.
    ls_btn-column     = lv_col.
    ls_btn-length     = 14.
    ls_btn-vislength  = 14.
    ls_btn-input_fld  = 'X'.
    APPEND ls_btn TO lt_fields.

    ls_header-program = lc_tgt_prog.
    CALL FUNCTION 'RPY_DYNPRO_INSERT'
      EXPORTING
        header                = ls_header
        suppress_exist_checks = 'X'
      TABLES
        containers            = lt_containers
        fields_to_containers  = lt_fields
        flow_logic            = lt_flow
      EXCEPTIONS
        OTHERS                = 1.
    WRITE: / |Screen 9001 updated with Execute button rc={ sy-subrc }.|.
  ENDIF.

  DELETE FROM eudb WHERE relid IN ('CU', 'IA') AND name = @lc_tgt_prog.
  COMMIT WORK AND WAIT.

  DATA: lv_src_rsm TYPE rsmpe-program,
        lv_tgt_rsm TYPE rsmpe-program.
  lv_src_rsm = lc_src_prog.
  lv_tgt_rsm = lc_tgt_prog.

  CALL FUNCTION 'CUA_COPY'
    EXPORTING
      progname = lv_src_rsm
      newname  = lv_tgt_rsm
      spras    = 'D'
    EXCEPTIONS
      error    = 1
      OTHERS   = 2.

  CALL FUNCTION 'CUA_COPY'
    EXPORTING
      progname = lv_src_rsm
      newname  = lv_tgt_rsm
      spras    = 'E'
    EXCEPTIONS
      error    = 1
      OTHERS   = 2.

  GENERATE REPORT lc_tgt_prog.
  WRITE: / |GENERATE REPORT { lc_tgt_prog } rc={ sy-subrc }.|.
  COMMIT WORK AND WAIT.
