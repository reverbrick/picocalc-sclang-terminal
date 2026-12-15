' picoterm - sclang terminal for the ClockworkPi PicoCalc
' PicoMite MMBasic 6.x, OPTION PLATFORM PicoCalc. The console is the
' mainboard USB-C (CH340 -> COM1 GP0/GP1); see PROTOCOL.md for framing.
OPTION EXPLICIT
OPTION DEFAULT INTEGER
CONST VER$ = "0.5.0"
CONST COLS = 40, FH = 12
CONST IW = 38, ORMAX = 18
CONST OMAX = 200, LMAX = 120, LW = 120, HMAX = 20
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
DIM SHOWN(ORMAX - 1)
' screen layout: normal (output above input) or piece view (editor above output)
DIM OTOP = 1, OROWS = 18, SEPROW = 19, ITOP = 20, IROWS = 6
' piece view: the input buffer holds the piece; PMOD = unsaved changes
DIM PIECE = 0, PMOD = 0, PFIRST = 0, PESC = 0
DIM PNAME$ = ""
DIM OCNT = 0, SCRB = 0, ODIRTY = 0, ODT = 0, INERR = 0
' input buffer
DIM L$(LMAX - 1) LENGTH LW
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
FOR i = 0 TO ORMAX - 1 : SHOWN(i) = -2 : NEXT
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
    ' full redraws wait for a pause, so a piece arriving line by line draws once
    IF IDIRTY = 1 OR (IDIRTY = 2 AND TIMER - LASTIN > 60) THEN DrawInput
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
      IF PIECE = 0 THEN ClearInput : L$(0) = LEFT$(p$, LW - 4) : CC = LEN(L$(0))
    CASE "G"
      IF PIECE = 0 AND LCNT < LMAX THEN
        LCNT = LCNT + 1 : CL = LCNT - 1 : L$(CL) = LEFT$(p$, LW - 4) : CC = LEN(L$(CL)) : IDIRTY = 2
        IF BLOCKMODE = 0 THEN BLOCKMODE = 1 : SDIRTY = 1
      ENDIF
    CASE "P"
      ' a piece: P name, then one L frame per line
      IF PIECE = 0 THEN SetLayout 1
      ClearInput : PNAME$ = LEFT$(p$, 20) : PMOD = 0 : PFIRST = 1 : SDIRTY = 1
      DrawSep
    CASE "L"
      IF PFIRST THEN
        L$(0) = LEFT$(p$, LW - 4) : PFIRST = 0
      ELSEIF LCNT < LMAX THEN
        L$(LCNT) = LEFT$(p$, LW - 4) : LCNT = LCNT + 1
      ENDIF
      IDIRTY = 2
    CASE "A"
      ' lines added to the open piece (keep)
      IF PIECE AND LCNT < LMAX THEN
        L$(LCNT) = LEFT$(p$, LW - 4) : LCNT = LCNT + 1 : IDIRTY = 2
        IF PMOD = 0 THEN PMOD = 1 : SDIRTY = 1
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
  IF PIECE THEN
    IF PieceKey(c) THEN EXIT SUB
  ENDIF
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
  IF LEN(L$(CL)) + LEN(t$) > LW - 4 THEN EXIT SUB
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
    IF LEN(L$(CL - 1)) + LEN(L$(CL)) > LW - 4 THEN EXIT SUB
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

' ---------------------------------------------------------------- piece view
' Keys of the piece view; returns 1 if the key was handled here.
FUNCTION PieceKey(c)
  PieceKey = 1
  IF c <> 27 THEN PESC = 0
  SELECT CASE c
    CASE K_F1
      FireLines CL, CL
    CASE K_F2
      FirePara
    CASE K_F5
      FireAll
    CASE 19
      SavePiece
    CASE 27
      IF PMOD AND PESC = 0 THEN
        AddOut "unsaved: Ctrl+S saves, Esc again leaves", C_WARN : PESC = 1
      ELSE
        LeavePiece
      ENDIF
    CASE K_UP
      IF CL > 0 THEN CL = CL - 1 : CC = MIN(CC, LEN(L$(CL))) : IDIRTY = 2
    CASE K_DN
      IF CL < LCNT - 1 THEN CL = CL + 1 : CC = MIN(CC, LEN(L$(CL))) : IDIRTY = 2
    CASE K_PGUP
      CL = MAX(0, CL - IROWS + 1) : CC = MIN(CC, LEN(L$(CL))) : IDIRTY = 2
    CASE K_PGDN
      CL = MIN(LCNT - 1, CL + IROWS - 1) : CC = MIN(CC, LEN(L$(CL))) : IDIRTY = 2
    CASE 13
      SplitLine : Touched
    CASE 8, 127, 9, 32 TO 126
      PieceKey = 0 : Touched
    CASE ELSE
      PieceKey = 0
  END SELECT
END FUNCTION

SUB Touched
  IF PMOD = 0 THEN PMOD = 1 : SDIRTY = 1
END SUB

SUB SetLayout(m)
  LOCAL r
  PIECE = m
  IF m THEN
    ITOP = 1 : IROWS = 19 : SEPROW = 20 : OTOP = 21 : OROWS = 5 : BLOCKMODE = 1
  ELSE
    OTOP = 1 : OROWS = 18 : SEPROW = 19 : ITOP = 20 : IROWS = 6 : BLOCKMODE = 0
  ENDIF
  CLS C_BG
  FOR r = 0 TO ORMAX - 1 : SHOWN(r) = -2 : NEXT
  SCRB = 0 : ODIRTY = 1 : IDIRTY = 2 : SDIRTY = 1 : ITOPL = 0
  DrawSep
END SUB

SUB LeavePiece
  ClearInput : PNAME$ = "" : PMOD = 0 : PESC = 0
  SetLayout 0
END SUB

' a Strudel score (NAME.strudel) always plays as a whole, through rustel
FUNCTION IsScore()
  IsScore = 0
  IF RIGHT$(PNAME$, 8) = ".strudel" THEN IsScore = 1
END FUNCTION

' send lines a..b as one block (comment and blank lines included; the Brick skips them)
SUB FireLines(a, b)
  LOCAL j, n
  IF IsScore() THEN FireAll : EXIT SUB
  n = 0
  FOR j = a TO b
    IF L$(j) <> "" THEN n = n + 1
  NEXT
  IF n = 0 THEN EXIT SUB
  PRINT CHR$(RS); "C";
  FOR j = a TO b
    PRINT L$(j);
    IF j < b THEN PRINT CHR$(10);
  NEXT
  PRINT CHR$(US);
  IF b > a THEN AddOut "> " + L$(a) + " (+" + STR$(b - a) + ")", C_ECHO ELSE AddOut "> " + L$(a), C_ECHO
  INERR = 0 : SCRB = 0
END SUB

' the paragraph around the cursor: lines up to the blank lines around it
SUB FirePara
  LOCAL a, b
  IF IsScore() THEN FireAll : EXIT SUB
  IF L$(CL) = "" THEN EXIT SUB
  a = CL : b = CL
  DO WHILE a > 0
    IF L$(a - 1) = "" THEN EXIT DO
    a = a - 1
  LOOP
  DO WHILE b < LCNT - 1
    IF L$(b + 1) = "" THEN EXIT DO
    b = b + 1
  LOOP
  FireLines a, b
END SUB

' the whole piece: the Brick plays every line, and tracks not in it stop
SUB FireAll
  LOCAL j
  PRINT CHR$(RS); "Cpiece";
  IF IsScore() THEN PRINT " "; PNAME$;
  FOR j = 0 TO LCNT - 1 : PRINT CHR$(10); L$(j); : NEXT
  PRINT CHR$(US);
  AddOut "> all of " + PNAME$, C_ECHO
  INERR = 0 : SCRB = 0
END SUB

SUB SavePiece
  LOCAL j
  PRINT CHR$(RS); "W"; PNAME$;
  FOR j = 0 TO LCNT - 1 : PRINT CHR$(10); L$(j); : NEXT
  PRINT CHR$(US);
  PMOD = 0 : SDIRTY = 1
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
  IF PIECE THEN
    s$ = " " + PNAME$
    IF PMOD THEN s$ = s$ + "*"
    s$ = s$ + "  " + STR$(CL + 1) + "/" + STR$(LCNT)
  ELSE
    s$ = " sclang "
    IF BLOCKMODE THEN s$ = s$ + " BLOCK" ELSE s$ = s$ + " LINE "
  ENDIF
  IF SCRB > 0 THEN s$ = s$ + "  scroll -" + STR$(SCRB)
  s$ = s$ + SPACE$(COLS)
  s$ = LEFT$(LEFT$(s$, COLS - 12) + SPACE$(12), COLS - 12) + RIGHT$(SPACE$(12) + "host:" + HOST$ + " ", 12)
  TEXT 0, 0, s$, "LT", 1, 1, RGB(255, 255, 255), C_BAR
  SDIRTY = 0
END SUB

SUB DrawSep
  LOCAL s$
  IF PIECE THEN s$ = "F1 line F2 para F5 all F4 hush ^S save" ELSE s$ = "F1 blk F2 run F3 stop F4 hush F5 clr"
  IF PIECE AND IsScore() THEN s$ = "F5 play  F3 stop  F4 hush  ^S save"
  TEXT 0, SEPROW * FH, LEFT$(s$ + SPACE$(COLS), COLS), "LT", 1, 1, C_DIM, RGB(30, 30, 30)
END SUB

SUB DrawRow(j)
  ' input row for buffer line j, with horizontal scroll on the cursor line
  LOCAL off, y, p$, s$, col
  y = (ITOP + j - ITOPL) * FH
  col = C_IN
  IF PIECE THEN
    p$ = "  "
    IF LEFT$(L$(j), 2) = "//" THEN col = C_DIM
    IF LEFT$(L$(j), 6) = "scene " THEN col = C_WARN
    IF LEFT$(L$(j), 1) = "_" THEN col = RGB(0, 110, 0)
  ELSEIF j = 0 THEN
    p$ = "> "
  ELSE
    p$ = ". "
  ENDIF
  off = 0
  IF j = CL AND CC >= IW THEN off = CC - IW + 1
  s$ = MID$(L$(j), off + 1, IW)
  TEXT 0, y, p$ + s$ + SPACE$(IW - LEN(s$)), "LT", 1, 1, col, C_BG
  IF j = CL THEN
    s$ = MID$(L$(j), CC + 1, 1)
    IF s$ = "" THEN s$ = " "
    TEXT (2 + CC - off) * 8, y, s$, "LT", 1, 1, C_BG, C_CUR
  ENDIF
END SUB

SUB DrawInput
  LOCAL r
  IF PIECE AND IDIRTY = 2 THEN SDIRTY = 1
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
