' picoterm - sclang terminal for the ClockworkPi PicoCalc
' PicoMite MMBasic 6.x, OPTION PLATFORM PicoCalc. The console is the
' mainboard USB-C (CH340 -> COM1 GP0/GP1); see PROTOCOL.md for framing.
OPTION EXPLICIT
OPTION DEFAULT INTEGER
CONST VER$ = "0.3"
CONST COLS = 40, FH = 12
CONST OTOP = 1, OROWS = 18, SEPROW = 19, ITOP = 20, IROWS = 6, IW = 38
CONST OMAX = 200, LMAX = 40, HMAX = 20
CONST K_UP = 128, K_DN = 129, K_LT = 130, K_RT = 131
CONST K_HOME = 134, K_END = 135, K_PGUP = 136, K_PGDN = 137
CONST K_F1 = 145, K_F2 = 146, K_F3 = 147, K_F4 = 148, K_F5 = 149
CONST RS = 30, US = 31
CONST CMD_STOP$ = "CmdPeriod.run;"
CONST CMD_HUSH$ = "hush"

DIM C_BG, C_OUT, C_ERR, C_WARN, C_RES, C_ECHO, C_BAR, C_DIM, C_CUR, C_IN
C_BG = RGB(0, 0, 0) : C_OUT = RGB(190, 190, 190) : C_ERR = RGB(255, 90, 90)
C_WARN = RGB(255, 200, 0) : C_RES = RGB(255, 255, 255) : C_ECHO = RGB(0, 170, 0)
C_BAR = RGB(0, 70, 120) : C_DIM = RGB(120, 120, 120) : C_CUR = RGB(0, 255, 0)
C_IN = RGB(0, 255, 0)

' output: ring buffer of wrapped lines, OCNT = lines ever added
DIM O$(OMAX - 1) LENGTH COLS
DIM OC(OMAX - 1)
DIM SHOWN(OROWS - 1)
DIM OCNT = 0, SCRB = 0, ODIRTY = 0, ODT = 0, INERR = 0
' input buffer
DIM L$(LMAX - 1) LENGTH 255
DIM LCNT = 1, CL = 0, CC = 0, ITOPL = 0, IDIRTY = 2, BLOCKMODE = 0
' history
DIM H$(HMAX - 1) LENGTH 255
DIM HCNT = 0, HPOS = 0
' link
DIM FR$ LENGTH 255
DIM INFR = 0, LASTIN = 0, LASTHB = -10000, HOSTT = -100000, SDIRTY = 1
DIM HOST$ = "--"
DIM k$, i, quit = 0

OPTION BREAK 0
OPTION CONSOLE SERIAL
CLS C_BG
FOR i = 0 TO OROWS - 1 : SHOWN(i) = -2 : NEXT
DrawSep
AddOut "picoterm " + VER$ + "  waiting for host...", C_DIM
SendHello

DO
  k$ = INKEY$
  IF k$ <> "" THEN
    HandleByte ASC(k$)
    LASTIN = TIMER
  ELSEIF INFR = 0 THEN
    IF ODIRTY THEN
      IF TIMER - LASTIN > 40 OR TIMER - ODT > 500 THEN DrawOut
    ENDIF
    IF IDIRTY THEN DrawInput
    IF SDIRTY THEN DrawStatus
    IF TIMER - LASTHB > 2000 THEN SendHello
    IF HOST$ <> "--" AND TIMER - HOSTT > 5000 THEN HOST$ = "--" : SDIRTY = 1
  ENDIF
LOOP UNTIL quit

PRINT CHR$(RS); "B"; CHR$(US);
OPTION CONSOLE BOTH
OPTION BREAK 3
CLS
PRINT "picoterm ended"
END

' ---------------------------------------------------------------- input bytes
SUB HandleByte(c)
  IF INFR THEN
    IF c = US THEN
      INFR = 0
      HandleFrame FR$
    ELSEIF c = RS THEN
      FR$ = ""
    ELSEIF LEN(FR$) < 254 THEN
      FR$ = FR$ + CHR$(c)
    ENDIF
  ELSEIF c = RS THEN
    INFR = 1 : FR$ = ""
  ELSE
    HandleKey c
  ENDIF
END SUB

SUB HandleFrame(f$)
  LOCAL t$, p$
  t$ = LEFT$(f$, 1) : p$ = MID$(f$, 2)
  HOSTT = TIMER
  SELECT CASE t$
    CASE "O"
      AddOut p$, LineColour(p$)
    CASE "S"
      IF HOST$ <> p$ THEN HOST$ = p$ : SDIRTY = 1
    CASE "X"
      ClearOut
    CASE "E"
      ClearInput : L$(0) = p$ : CC = LEN(p$)
    CASE "e"
      IF LCNT < LMAX THEN
        LCNT = LCNT + 1 : CL = LCNT - 1 : L$(CL) = p$ : CC = LEN(p$) : IDIRTY = 2
        IF BLOCKMODE = 0 THEN BLOCKMODE = 1 : SDIRTY = 1
      ENDIF
  END SELECT
  IF HOST$ = "--" THEN HOST$ = "?" : SDIRTY = 1
  PRINT CHR$(6);
END SUB

FUNCTION LineColour(s$)
  IF LEFT$(s$, 3) = "-> " THEN INERR = 0
  IF LEFT$(s$, 5) = "ERROR" OR LEFT$(s$, 7) = "FAILURE" THEN INERR = 1
  IF INERR THEN
    LineColour = C_ERR
    IF LEFT$(s$, 2) = "^^" THEN INERR = 0
  ELSEIF LEFT$(s$, 7) = "WARNING" THEN
    LineColour = C_WARN
  ELSEIF LEFT$(s$, 3) = "-> " THEN
    LineColour = C_RES
  ELSE
    LineColour = C_OUT
  ENDIF
END FUNCTION

' ---------------------------------------------------------------- keys
SUB HandleKey(c)
  SELECT CASE c
    CASE 13
      IF BLOCKMODE THEN SplitLine ELSE SendBuffer
    CASE 8
      BackSpace
    CASE 127
      DelFwd
    CASE 9
      InsText "  "
    CASE 27
      ClearInput
    CASE 3
      quit = 1
    CASE K_LT
      IF CC > 0 THEN
        CC = CC - 1 : IDIRTY = MAX(IDIRTY, 1)
      ELSEIF CL > 0 THEN
        CL = CL - 1 : CC = LEN(L$(CL)) : IDIRTY = 2
      ENDIF
    CASE K_RT
      IF CC < LEN(L$(CL)) THEN
        CC = CC + 1 : IDIRTY = MAX(IDIRTY, 1)
      ELSEIF CL < LCNT - 1 THEN
        CL = CL + 1 : CC = 0 : IDIRTY = 2
      ENDIF
    CASE K_HOME
      CC = 0 : IDIRTY = MAX(IDIRTY, 1)
    CASE K_END
      CC = LEN(L$(CL)) : IDIRTY = MAX(IDIRTY, 1)
    CASE K_UP
      IF CL > 0 THEN
        CL = CL - 1 : CC = MIN(CC, LEN(L$(CL))) : IDIRTY = 2
      ELSE
        HistMove -1
      ENDIF
    CASE K_DN
      IF CL < LCNT - 1 THEN
        CL = CL + 1 : CC = MIN(CC, LEN(L$(CL))) : IDIRTY = 2
      ELSE
        HistMove 1
      ENDIF
    CASE K_PGUP
      SCRB = MIN(SCRB + OROWS - 2, MAX(0, MIN(OCNT, OMAX) - OROWS))
      ODIRTY = 1 : ODT = TIMER : SDIRTY = 1
    CASE K_PGDN
      SCRB = MAX(0, SCRB - (OROWS - 2))
      ODIRTY = 1 : ODT = TIMER : SDIRTY = 1
    CASE K_F1
      BLOCKMODE = 1 - BLOCKMODE : SDIRTY = 1 : IDIRTY = 2
    CASE K_F2
      SendBuffer
    CASE K_F3
      SendCode CMD_STOP$
    CASE K_F4
      SendCode CMD_HUSH$
    CASE K_F5
      ClearOut
    CASE 32 TO 126
      InsText CHR$(c)
  END SELECT
END SUB

SUB InsText(t$)
  IF LEN(L$(CL)) + LEN(t$) > 250 THEN EXIT SUB
  L$(CL) = LEFT$(L$(CL), CC) + t$ + MID$(L$(CL), CC + 1)
  CC = CC + LEN(t$)
  IDIRTY = MAX(IDIRTY, 1)
END SUB

SUB BackSpace
  LOCAL j
  IF CC > 0 THEN
    L$(CL) = LEFT$(L$(CL), CC - 1) + MID$(L$(CL), CC + 1)
    CC = CC - 1 : IDIRTY = MAX(IDIRTY, 1)
  ELSEIF CL > 0 THEN
    IF LEN(L$(CL - 1)) + LEN(L$(CL)) > 250 THEN EXIT SUB
    CC = LEN(L$(CL - 1))
    L$(CL - 1) = L$(CL - 1) + L$(CL)
    FOR j = CL TO LCNT - 2 : L$(j) = L$(j + 1) : NEXT
    L$(LCNT - 1) = ""
    LCNT = LCNT - 1 : CL = CL - 1 : IDIRTY = 2
  ENDIF
END SUB

SUB DelFwd
  IF CC < LEN(L$(CL)) THEN
    L$(CL) = LEFT$(L$(CL), CC) + MID$(L$(CL), CC + 2)
    IDIRTY = MAX(IDIRTY, 1)
  ELSEIF CL < LCNT - 1 THEN
    CL = CL + 1 : CC = 0 : BackSpace
  ENDIF
END SUB

SUB SplitLine
  LOCAL j, ind
  IF LCNT >= LMAX THEN EXIT SUB
  FOR j = LCNT - 1 TO CL + 1 STEP -1 : L$(j + 1) = L$(j) : NEXT
  ' keep the indentation of the line being split
  ind = 0
  DO WHILE ind < CC AND MID$(L$(CL), ind + 1, 1) = " "
    ind = ind + 1
  LOOP
  L$(CL + 1) = SPACE$(ind) + MID$(L$(CL), CC + 1)
  L$(CL) = LEFT$(L$(CL), CC)
  LCNT = LCNT + 1 : CL = CL + 1 : CC = ind : IDIRTY = 2
END SUB

SUB ClearInput
  LOCAL j
  FOR j = 0 TO LCNT - 1 : L$(j) = "" : NEXT
  LCNT = 1 : CL = 0 : CC = 0 : ITOPL = 0 : HPOS = HCNT : IDIRTY = 2
END SUB

' ---------------------------------------------------------------- history
SUB HistPush
  LOCAL s$, j
  s$ = L$(0)
  FOR j = 1 TO LCNT - 1
    IF LEN(s$) + LEN(L$(j)) > 253 THEN EXIT SUB
    s$ = s$ + CHR$(10) + L$(j)
  NEXT
  IF HCNT > 0 THEN
    IF H$(HCNT - 1) = s$ THEN HPOS = HCNT : EXIT SUB
  ENDIF
  IF HCNT = HMAX THEN
    FOR j = 0 TO HMAX - 2 : H$(j) = H$(j + 1) : NEXT
    HCNT = HCNT - 1
  ENDIF
  H$(HCNT) = s$ : HCNT = HCNT + 1 : HPOS = HCNT
END SUB

SUB HistMove(d)
  LOCAL s$, p
  IF HPOS + d < 0 OR HPOS + d > HCNT THEN EXIT SUB
  HPOS = HPOS + d
  FOR p = 0 TO LCNT - 1 : L$(p) = "" : NEXT
  LCNT = 1
  IF HPOS < HCNT THEN
    s$ = H$(HPOS)
    p = INSTR(s$, CHR$(10))
    DO WHILE p > 0 AND LCNT < LMAX
      L$(LCNT - 1) = LEFT$(s$, p - 1) : s$ = MID$(s$, p + 1) : LCNT = LCNT + 1
      p = INSTR(s$, CHR$(10))
    LOOP
    L$(LCNT - 1) = s$
  ENDIF
  CL = LCNT - 1 : CC = LEN(L$(CL)) : ITOPL = 0 : IDIRTY = 2
END SUB

' ---------------------------------------------------------------- sending
SUB SendBuffer
  LOCAL j, empty
  empty = 1
  FOR j = 0 TO LCNT - 1
    IF L$(j) <> "" THEN empty = 0
  NEXT
  IF empty THEN EXIT SUB
  PRINT CHR$(RS); "C";
  FOR j = 0 TO LCNT - 1
    PRINT L$(j);
    IF j < LCNT - 1 THEN PRINT CHR$(10);
  NEXT
  PRINT CHR$(US);
  FOR j = 0 TO LCNT - 1
    IF j = 0 THEN AddOut "> " + L$(j), C_ECHO ELSE AddOut "  " + L$(j), C_ECHO
  NEXT
  INERR = 0 : SCRB = 0
  HistPush
  ClearInput
END SUB

SUB SendCode(s$)
  PRINT CHR$(RS); "C"; s$; CHR$(US);
  AddOut "> " + s$, C_ECHO
  INERR = 0 : SCRB = 0
END SUB

SUB SendHello
  PRINT CHR$(RS); "Hpicoterm "; VER$; CHR$(US);
  LASTHB = TIMER
END SUB

' ---------------------------------------------------------------- drawing
SUB AddOut(s$, col)
  LOCAL p
  p = 1
  DO
    O$(OCNT MOD OMAX) = MID$(s$, p, COLS)
    OC(OCNT MOD OMAX) = col
    OCNT = OCNT + 1 : p = p + COLS
    IF SCRB > 0 THEN SCRB = MIN(SCRB + 1, OMAX - OROWS)
  LOOP UNTIL p > LEN(s$)
  IF ODIRTY = 0 THEN ODT = TIMER
  ODIRTY = 1
END SUB

SUB ClearOut
  LOCAL r
  ' one filled box is much faster than repainting every row with spaces
  BOX 0, OTOP * FH, COLS * 8, OROWS * FH, 0, C_BG, C_BG
  FOR r = 0 TO OROWS - 1 : SHOWN(r) = -1 : NEXT
  OCNT = 0 : SCRB = 0 : INERR = 0 : ODIRTY = 0 : SDIRTY = 1
END SUB

SUB DrawOut
  LOCAL r, n, y
  FOR r = 0 TO OROWS - 1
    n = OCNT - SCRB - OROWS + r
    IF n < 0 OR n < OCNT - OMAX THEN n = -1
    IF SHOWN(r) <> n THEN
      y = (OTOP + r) * FH
      IF n < 0 THEN
        TEXT 0, y, SPACE$(COLS), "LT", 1, 1, C_OUT, C_BG
      ELSE
        TEXT 0, y, O$(n MOD OMAX) + SPACE$(COLS - LEN(O$(n MOD OMAX))), "LT", 1, 1, OC(n MOD OMAX), C_BG
      ENDIF
      SHOWN(r) = n
    ENDIF
  NEXT
  ODIRTY = 0
END SUB

SUB DrawStatus
  LOCAL s$
  s$ = " sclang "
  IF BLOCKMODE THEN s$ = s$ + " BLOCK" ELSE s$ = s$ + " LINE "
  IF SCRB > 0 THEN s$ = s$ + "  scroll -" + STR$(SCRB)
  s$ = s$ + SPACE$(COLS)
  s$ = LEFT$(LEFT$(s$, COLS - 12) + SPACE$(12), COLS - 12) + RIGHT$(SPACE$(12) + "host:" + HOST$ + " ", 12)
  TEXT 0, 0, s$, "LT", 1, 1, RGB(255, 255, 255), C_BAR
  SDIRTY = 0
END SUB

SUB DrawSep
  TEXT 0, SEPROW * FH, LEFT$("F1 blk F2 run F3 stop F4 hush F5 clr" + SPACE$(COLS), COLS), "LT", 1, 1, C_DIM, RGB(30, 30, 30)
END SUB

SUB DrawRow(j)
  ' input row for buffer line j, with horizontal scroll on the cursor line
  LOCAL off, y, p$, s$
  y = (ITOP + j - ITOPL) * FH
  IF j = 0 THEN p$ = "> " ELSE p$ = ". "
  off = 0
  IF j = CL AND CC >= IW THEN off = CC - IW + 1
  s$ = MID$(L$(j), off + 1, IW)
  TEXT 0, y, p$ + s$ + SPACE$(IW - LEN(s$)), "LT", 1, 1, C_IN, C_BG
  IF j = CL THEN
    s$ = MID$(L$(j), CC + 1, 1)
    IF s$ = "" THEN s$ = " "
    TEXT (2 + CC - off) * 8, y, s$, "LT", 1, 1, C_BG, C_CUR
  ENDIF
END SUB

SUB DrawInput
  LOCAL r
  IF CL < ITOPL THEN ITOPL = CL : IDIRTY = 2
  IF CL > ITOPL + IROWS - 1 THEN ITOPL = CL - IROWS + 1 : IDIRTY = 2
  IF IDIRTY = 1 THEN
    DrawRow CL
  ELSE
    FOR r = 0 TO IROWS - 1
      IF ITOPL + r < LCNT THEN
        DrawRow ITOPL + r
      ELSE
        TEXT 0, (ITOP + r) * FH, SPACE$(COLS), "LT", 1, 1, C_IN, C_BG
      ENDIF
    NEXT
  ENDIF
  IDIRTY = 0
END SUB
