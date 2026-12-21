' picoterm - sclang terminal for the ClockworkPi PicoCalc
' PicoMite MMBasic 6.x, OPTION PLATFORM PicoCalc. The console is the
' mainboard USB-C (CH340 -> COM1 GP0/GP1); see PROTOCOL.md for framing.
OPTION EXPLICIT
OPTION DEFAULT INTEGER
CONST VER$ = "0.18"
' 1 = like an amber monitor, 0 = colours
CONST AMBER = 1
CONST COLS = 40, FH = 12
CONST IW = 38, ORMAX = 18
CONST OMAX = 200, LMAX = 120, LW = 120, HMAX = 20
CONST K_UP = 128, K_DN = 129, K_LT = 130, K_RT = 131
CONST K_HOME = 134, K_END = 135, K_PGUP = 136, K_PGDN = 137
CONST K_F1 = 145, K_F2 = 146, K_F3 = 147, K_F4 = 148, K_F5 = 149
' Shift+F1 to F5. MMBasic only sees Ctrl 0.3 s after it's pressed, Shift at once
CONST K_F6 = 150, K_F7 = 151, K_F8 = 152, K_F9 = 153, K_F10 = 154
' combinations, only with our keyboard firmware (1.F). K_P... come before a digit:
' mute and solo lane n, Ctrl+n pressed (mute at once) and released, Shift+Left (1), Right (2)
CONST K_CENT = 155, K_CLT = 156, K_CRT = 157, K_CUP = 158, K_CDN = 159, K_ALT = 139
CONST K_PMUTE = 138, K_PSOLO = 140, K_PDOWN = 141, K_PUP = 142, K_PSHIFT = 143
CONST RS = 30, US = 31
CONST CMD_STOP$ = "CmdPeriod.run;"
CONST CMD_HUSH$ = "hush"

DIM C_BG, C_OUT, C_ERR, C_WARN, C_RES, C_ECHO, C_BAR, C_BART, C_SEP, C_DIM, C_CUR, C_IN, C_MUTE
DIM C_LIT, C_LITT
' parts of a score: other, function, string, number, lane name, comment
DIM SY(5)
IF AMBER THEN
  ' deep orange in different shades; errors and the status bar are inverse
  C_BG = RGB(16, 6, 0) : C_OUT = RGB(205, 95, 0) : C_ERR = RGB(255, 80, 0)
  C_WARN = RGB(255, 180, 40) : C_RES = RGB(255, 200, 110) : C_ECHO = RGB(165, 60, 0)
  C_BAR = RGB(215, 100, 0) : C_BART = C_BG : C_SEP = RGB(56, 22, 0) : C_DIM = RGB(160, 85, 25)
  C_CUR = RGB(255, 200, 110) : C_IN = RGB(255, 135, 0) : C_MUTE = RGB(105, 42, 0)
  C_LIT = RGB(255, 165, 30) : C_LITT = C_BG
  SY(0) = RGB(190, 88, 0) : SY(1) = C_IN : SY(2) = RGB(255, 200, 110)
  SY(3) = RGB(255, 85, 10) : SY(4) = RGB(255, 180, 40) : SY(5) = C_DIM
ELSE
  C_BG = RGB(0, 0, 0) : C_OUT = RGB(190, 190, 190) : C_ERR = RGB(255, 90, 90)
  C_WARN = RGB(255, 200, 0) : C_RES = RGB(255, 255, 255) : C_ECHO = RGB(0, 170, 0)
  C_BAR = RGB(0, 70, 120) : C_BART = C_RES : C_SEP = RGB(30, 30, 30) : C_DIM = RGB(120, 120, 120)
  C_CUR = RGB(0, 255, 0) : C_IN = RGB(0, 255, 0) : C_MUTE = RGB(0, 110, 0)
  C_LIT = RGB(0, 90, 170) : C_LITT = C_RES
  SY(0) = C_OUT : SY(1) = RGB(90, 170, 255) : SY(2) = C_IN
  SY(3) = RGB(255, 150, 60) : SY(4) = C_WARN : SY(5) = C_DIM
ENDIF

' output: ring buffer of wrapped lines, OCNT = lines ever added
DIM O$(OMAX - 1) LENGTH COLS
DIM OC(OMAX - 1)
DIM SHOWN(ORMAX - 1)
' screen layout: normal (output above input) or piece view (editor above output)
DIM OTOP = 1, OROWS = 18, SEPROW = 19, ITOP = 20, IROWS = 6
' piece view: the input buffer holds the piece; PMOD = unsaved changes. Below the output
' is a command line, PROW: Q$ = its text, QC = its cursor, QON = it has the keys,
' QW = the last Enter only warned
CONST PROW = 25
DIM Q$ LENGTH LW
DIM QC = 0, QON = 0, QW = 0, QDIRTY = 0
DIM PIECE = 0, PMOD = 0, PFIRST = 0, PGEN = 0
DIM PNAME$ = ""
DIM OCNT = 0, SCRB = 0, ODIRTY = 0, ODT = 0, INERR = 0
' input buffer
DIM L$(LMAX - 1) LENGTH LW
DIM LCNT = 1, CL = 0, CC = 0, ITOPL = 0, IDIRTY = 2, BLOCKMODE = 0
' the coloured runs of the score lines on screen, worked out once per text:
' TS$ = the line, TR$ = its runs, two bytes each: kind + 1, length
CONST TMX = 19
DIM TS$(TMX - 1) LENGTH LW
DIM TR$(TMX - 1) LENGTH 250
' what is on each row of the input: CHR$(scroll + 1), CHR$(line + 1), text; CROW = the cursor's row,
' IALL = draw every row
DIM RW$(TMX - 1) LENGTH 122
DIM CROW = 0, IALL = 1
' PFX: first half of a combination
DIM PFX = 0
' Ctrl+K was pressed: the next scene key stores
DIM SCK = 0
' undo: record n says that UM(n) lines at UJ(n) stand where UK(n) lines were, kept
' in UL$() from slot UP(n), and what kind of change it was (see UndoMark)
CONST UMX = 30, USL = 80
DIM UL$(USL - 1) LENGTH LW
DIM UJ(UMX - 1), UM(UMX - 1), UK(UMX - 1), UP(UMX - 1), UG(UMX - 1), UX(UMX - 1), UY(UMX - 1)
DIM UCNT = 0, UTOP = 0, UUSED = 0, USLOT = 0, UTM = 0
' lines of a new lane still to come
DIM RJ = 0, RM = 0, RN = 0
CONST WORDC$ = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_$"
' history
DIM H$(HMAX - 1) LENGTH 255
DIM HCNT = 0, HPOS = 0
' link
DIM FR$ LENGTH 255
DIM INFR = 0, LASTIN = 0, LASTHB = -10000, HOSTT = -100000, SDIRTY = 1
DIM HOST$ = "--"
' the calc's battery in percent (-1: not known), and whether it charges
DIM BAT = -1, CHRG = 0, BATT = -100000, LASTKEY = -100000
DIM k$, i, quit = 0
' number mode: NS, NN = start and length of the selected number on line CL
DIM NUMM = 0, NS = 0, NN = 0, NDEC = 0
' lights: the parts of a score that sound now (line, column, length, end time).
' HLOK = the text is still the one that was sent, so the positions fit
CONST HMX = 40
DIM HL(HMX - 1), HC(HMX - 1), HW(HMX - 1), HE(HMX - 1)
DIM HN = 0, HLOK = 0
' keys that arrived in the middle of a frame
DIM KQ$ LENGTH 255
' a playing score follows number changes: LPEND = change not sent yet
DIM LIVE = 0, LPEND = 0, LT0 = 0, LT1 = 0

' versions of MMBasic and of the keyboard's firmware, for the host's log ("?" if
' this MMBasic can't tell)
DIM MMV$ = STR$(MM.VER), KBV$ = "?"
ON ERROR SKIP 1
KBV$ = STR$(MM.INFO(BIOS))
ON ERROR CLEAR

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
    IF QDIRTY THEN DrawPrompt
    IF HN > 0 THEN ExpireLights
    IF SDIRTY THEN DrawStatus
    IF LPEND THEN
      IF TIMER - LT1 > 250 OR TIMER - LT0 > 700 THEN SendScore "live"
    ENDIF
    IF TIMER - BATT > 60000 AND TIMER - LASTKEY > 5000 THEN ReadBat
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
  LOCAL b
  IF INFR THEN
    IF c = US THEN
      INFR = 0
      HandleFrame FR$
      DO WHILE KQ$ <> ""
        b = ASC(KQ$) : KQ$ = MID$(KQ$, 2)
        HandleKey b
      LOOP
    ELSEIF c = RS THEN
      FR$ = ""
    ELSEIF c < 160 THEN
      ' a key pressed meanwhile: what the host sends is 160 and up (text + 128)
      IF LEN(KQ$) < 250 THEN KQ$ = KQ$ + CHR$(c)
    ELSEIF LEN(FR$) < 254 THEN
      FR$ = FR$ + CHR$(c - 128)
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
      IF PIECE THEN
        Q$ = LEFT$(p$, LW - 4) : QC = LEN(Q$) : PromptOn 1
      ELSE
        ClearInput : L$(0) = LEFT$(p$, LW - 4) : CC = LEN(L$(0))
      ENDIF
    CASE "G"
      IF PIECE = 0 AND LCNT < LMAX THEN
        LCNT = LCNT + 1 : CL = LCNT - 1 : L$(CL) = LEFT$(p$, LW - 4) : CC = LEN(L$(CL)) : IDIRTY = 2
        IF BLOCKMODE = 0 THEN BLOCKMODE = 1 : SDIRTY = 1
      ENDIF
    CASE "P"
      ' a piece: P name, then one L frame per line
      IF PIECE = 0 THEN SetLayout 1
      ClearInput : PNAME$ = LEFT$(p$, 20) : PMOD = 0 : PFIRST = 1 : SDIRTY = 1
      PromptOn 0
    CASE "L"
      IF PFIRST THEN
        L$(0) = LEFT$(p$, LW - 4) : PFIRST = 0
      ELSEIF LCNT < LMAX THEN
        L$(LCNT) = LEFT$(p$, LW - 4) : LCNT = LCNT + 1
      ENDIF
      IDIRTY = 2
    CASE "T"
      IF HLOK THEN AddLights p$
    CASE "V"
      SetSlider p$
    CASE "R"
      ' a new lane: R line old-count new-count, then one I frame per line
      RN = 0
      IF IsScore() THEN
        RJ = VAL(FIELD$(p$, 1, " ")) : RM = VAL(FIELD$(p$, 2, " "))
        RN = VAL(FIELD$(p$, 3, " "))
        IF LCNT < RJ + RM OR LCNT + RN - RM > LMAX THEN
          RN = 0
        ELSE
          IF NUMM THEN NumOff
          UndoMark RJ, RM, RN, 5
          Resize RJ, RM, RN
          CL = RJ : CC = 0
        ENDIF
      ENDIF
    CASE "I"
      IF RN > 0 THEN
        L$(RJ) = LEFT$(p$, LW - 4) : RJ = RJ + 1 : RN = RN - 1 : IDIRTY = 2
        IF RN = 0 THEN
          Touched
          IF LIVE THEN SendScore "play"
        ENDIF
      ENDIF
    CASE "M"
      ' what was just opened isn't in the file
      IF PIECE THEN PMOD = 1 : SDIRTY = 1
    CASE "N"
      SetTempo p$
    CASE "K"
      ' a scene chosen on the Brick
      SCK = 0 : SceneKey VAL(p$)
    CASE "Y"
      SetLine p$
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
  LOCAL f
  LASTKEY = TIMER
  IF c = K_PMUTE OR (c >= K_PSOLO AND c <= K_PSHIFT) THEN PFX = c : EXIT SUB
  IF PFX THEN
    f = PFX : PFX = 0
    IF c >= 49 AND c <= 57 THEN Combo f, c - 48 : EXIT SUB
  ENDIF
  IF c = K_ALT THEN EXIT SUB
  IF QON THEN
    IF PromptKey(c) THEN EXIT SUB
  ENDIF
  IF c = 9 OR NUMM THEN
    IF NumKey(c) THEN EXIT SUB
  ENDIF
  IF c = K_F3 OR c = K_F4 THEN LIVE = 0 : LPEND = 0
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
      IF LCNT = 1 AND WantsTab(L$(0)) THEN
        PRINT CHR$(RS); "Q"; L$(0); CHR$(US)
      ELSE
        InsText "  "
      ENDIF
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
      ScrollOut 1
    CASE K_PGDN
      ScrollOut -1
    CASE 26
      Undo
    CASE K_CENT
      SendBuffer
    CASE K_CLT
      WordJump -1
    CASE K_CRT
      WordJump 1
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

' the output one page back (d = 1) or on (-1)
SUB ScrollOut(d)
  SCRB = MAX(0, MIN(SCRB + d * (OROWS - 2), MAX(0, MIN(OCNT, OMAX) - OROWS)))
  ODIRTY = 1 : ODT = TIMER : SDIRTY = 1
END SUB

' f = K_P..., d = 1 to 9
SUB Combo(f, d)
  LOCAL j
  IF f = K_PUP THEN EXIT SUB
  IF f = K_PSHIFT THEN
    IF QON THEN
      IF d = 1 THEN QC = 0 ELSE QC = LEN(Q$)
      QDIRTY = 1
    ELSE
      IF NUMM THEN NumOff
      IF d = 1 THEN CC = 0 ELSE CC = LEN(L$(CL))
      IDIRTY = MAX(IDIRTY, 1)
    ENDIF
    EXIT SUB
  ENDIF
  IF IsScore() = 0 THEN EXIT SUB
  j = LaneN(d)
  IF j < 0 THEN AddOut "no lane " + STR$(d), C_WARN : EXIT SUB
  SELECT CASE f
    CASE K_PMUTE
      MarkAt j, "_", "live"
    CASE K_PSOLO
      MarkAt j, "S", "live"
    CASE K_PDOWN
      ' like Alt+n, without waiting for the bar
      MarkAt j, "_", "hold"
  END SELECT
END SUB

' the mark of the lane that starts on line j: "_", "S" or none
FUNCTION LaneMark$(j)
  LOCAL c
  DO WHILE MID$(L$(j), c + 1, 1) = " "
    c = c + 1
  LOOP
  IF LaneLabel(j, c) > 1 THEN LaneMark$ = MID$(L$(j), c + 1, 1)
  IF LaneMark$ <> "_" AND LaneMark$ <> "S" THEN LaneMark$ = ""
END FUNCTION

' the line of the n-th lane, -1 if there is none
FUNCTION LaneN(n)
  LOCAL j, c, k
  LaneN = -1
  FOR j = 0 TO LCNT - 1
    c = 0
    DO WHILE MID$(L$(j), c + 1, 1) = " "
      c = c + 1
    LOOP
    IF LaneLabel(j, c) > 0 THEN
      k = k + 1
      IF k = n THEN LaneN = j : EXIT FUNCTION
    ENDIF
  NEXT
END FUNCTION

' to the start of the next or previous word
SUB WordJump(d)
  LOCAL p
  IF d > 0 THEN
    IF CC >= LEN(L$(CL)) THEN
      IF CL < LCNT - 1 THEN CL = CL + 1 : CC = 0 : IDIRTY = 2
      EXIT SUB
    ENDIF
    p = CC + 1
    DO WHILE p <= LEN(L$(CL))
      IF IsWord(CL, p) = 0 THEN EXIT DO
      p = p + 1
    LOOP
    DO WHILE p <= LEN(L$(CL))
      IF IsWord(CL, p) THEN EXIT DO
      p = p + 1
    LOOP
    CC = p - 1
  ELSE
    IF CC = 0 THEN
      IF CL > 0 THEN CL = CL - 1 : CC = LEN(L$(CL)) : IDIRTY = 2
      EXIT SUB
    ENDIF
    p = CC
    DO WHILE p > 0
      IF IsWord(CL, p) THEN EXIT DO
      p = p - 1
    LOOP
    DO WHILE p > 0
      IF IsWord(CL, p) = 0 THEN EXIT DO
      p = p - 1
    LOOP
    CC = p
  ENDIF
  IDIRTY = MAX(IDIRTY, 1)
END SUB

FUNCTION IsWord(j, p)
  IsWord = 0
  IF INSTR(WORDC$, MID$(L$(j), p, 1)) > 0 THEN IsWord = 1
END FUNCTION

' to the lane above or below; in other pieces, to the next paragraph
SUB LaneJump(d)
  LOCAL j, c
  j = CL + d
  DO WHILE j >= 0 AND j < LCNT
    IF IsScore() THEN
      c = 0
      DO WHILE MID$(L$(j), c + 1, 1) = " "
        c = c + 1
      LOOP
      IF LaneLabel(j, c) > 0 THEN EXIT DO
    ELSEIF L$(j) <> "" THEN
      IF j = 0 THEN EXIT DO
      IF L$(j - 1) = "" THEN EXIT DO
    ENDIF
    j = j + d
  LOOP
  IF j < 0 OR j >= LCNT THEN EXIT SUB
  CL = j : CC = 0 : IDIRTY = 2
END SUB

SUB InsText(t$)
  IF LEN(L$(CL)) + LEN(t$) > LW - 4 THEN EXIT SUB
  UndoMark CL, 1, 1, 1
  L$(CL) = LEFT$(L$(CL), CC) + t$ + MID$(L$(CL), CC + 1)
  CC = CC + LEN(t$)
  IDIRTY = MAX(IDIRTY, 1)
END SUB

SUB BackSpace
  LOCAL j
  IF CC > 0 THEN
    UndoMark CL, 1, 1, 2
    L$(CL) = LEFT$(L$(CL), CC - 1) + MID$(L$(CL), CC + 1)
    CC = CC - 1 : IDIRTY = MAX(IDIRTY, 1)
  ELSEIF CL > 0 THEN
    IF LEN(L$(CL - 1)) + LEN(L$(CL)) > LW - 4 THEN EXIT SUB
    UndoMark CL - 1, 2, 1, 8
    CC = LEN(L$(CL - 1))
    L$(CL - 1) = L$(CL - 1) + L$(CL)
    FOR j = CL TO LCNT - 2 : L$(j) = L$(j + 1) : NEXT
    L$(LCNT - 1) = ""
    LCNT = LCNT - 1 : CL = CL - 1 : IDIRTY = 2
  ENDIF
END SUB

SUB DelFwd
  IF CC < LEN(L$(CL)) THEN
    UndoMark CL, 1, 1, 3
    L$(CL) = LEFT$(L$(CL), CC) + MID$(L$(CL), CC + 2)
    IDIRTY = MAX(IDIRTY, 1)
  ELSEIF CL < LCNT - 1 THEN
    CL = CL + 1 : CC = 0 : BackSpace
  ENDIF
END SUB

SUB SplitLine
  LOCAL j, ind
  IF LCNT >= LMAX THEN EXIT SUB
  UndoMark CL, 1, 2, 8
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
  LIVE = 0 : LPEND = 0 : HLOK = 0 : HN = 0 : IALL = 1 : UCNT = 0 : UUSED = 0 : RN = 0 : SCK = 0
  IF NUMM THEN NumOff
END SUB

' ---------------------------------------------------------------- lights
' p$: 6 bytes per light, each 160 + 0..93: line (2), column (2), length,
' time in 20 ms
SUB AddLights(p$)
  LOCAL n, m, j, c, w, t
  FOR n = 1 TO LEN(p$) - 5 STEP 6
    j = LightVal(p$, n) * 94 + LightVal(p$, n + 1)
    c = LightVal(p$, n + 2) * 94 + LightVal(p$, n + 3)
    w = LightVal(p$, n + 4)
    t = TIMER + LightVal(p$, n + 5) * 20
    m = 0
    DO WHILE m < HN
      IF HL(m) = j AND HC(m) = c THEN EXIT DO
      m = m + 1
    LOOP
    IF m < HMX THEN
      HL(m) = j : HC(m) = c : HW(m) = w : HE(m) = t
      IF m = HN THEN HN = HN + 1
      DrawSpan j, c, w, 1
    ENDIF
  NEXT
END SUB

FUNCTION LightVal(p$, n)
  LightVal = ASC(MID$(p$, n, 1)) - 32
END FUNCTION

SUB ExpireLights
  LOCAL m, j, c, w
  m = 0
  DO WHILE m < HN
    IF TIMER >= HE(m) THEN
      j = HL(m) : c = HC(m) : w = HW(m)
      HN = HN - 1
      HL(m) = HL(HN) : HC(m) = HC(HN) : HW(m) = HW(HN) : HE(m) = HE(HN)
      DrawSpan j, c, w, 0
    ELSE
      m = m + 1
    ENDIF
  LOOP
END SUB

' part of a score line, lit or as usual
SUB DrawSpan(j, c, w, lit)
  LOCAL off, a, n, y
  IF j < ITOPL OR j >= ITOPL + IROWS OR j >= LCNT THEN EXIT SUB
  off = RowOff(j) : a = c - off : n = w
  IF a < 0 THEN n = n + a : a = 0
  IF a + n > IW THEN n = IW - a
  IF n <= 0 THEN EXIT SUB
  y = (ITOP + j - ITOPL) * FH
  IF lit THEN
    TEXT (2 + a) * 8, y, MID$(L$(j), off + a + 1, n), "LT", 1, 1, C_LITT, C_LIT
  ELSE
    DrawText j, off + a, n, (2 + a) * 8, y
  ENDIF
  IF j = CL THEN DrawCursor
END SUB

' ---------------------------------------------------------------- number mode
' Tab selects the next number. As on the Brick, left and right change it by a
' small step, up and down by a big one. Returns 1 if the key was handled here.
FUNCTION NumKey(c)
  NumKey = 1
  SELECT CASE c
    CASE 9
      IF NUMM THEN NumKey = NextNum(NS + NN) ELSE NumKey = NextNum(CC - 1)
    CASE K_LT
      ChangeNum -1, 0
    CASE K_RT
      ChangeNum 1, 0
    CASE K_DN
      ChangeNum -1, 1
    CASE K_UP
      ChangeNum 1, 1
    CASE K_CLT
      ChangeNum -10, 0
    CASE K_CRT
      ChangeNum 10, 0
    CASE K_CDN
      ChangeNum -10, 1
    CASE K_CUP
      ChangeNum 10, 1
    CASE 27
      NumOff
    CASE 13
      NumOff
      ' on the one-line input Enter also sends
      IF BLOCKMODE = 0 THEN NumKey = 0
    CASE 48 TO 57
      ' typing a digit replaces the number
      UndoMark CL, 1, 1, 1
      L$(CL) = LEFT$(L$(CL), NS) + MID$(L$(CL), NS + NN + 1)
      CC = NS : NumOff : NumKey = 0
    CASE K_F1 TO K_F6, K_F10, K_CENT, 15, 19, 21
      NumKey = 0
    CASE ELSE
      NumOff : NumKey = 0
  END SELECT
END FUNCTION

SUB NumOff
  NUMM = 0 : IDIRTY = 2
  DrawSep
END SUB

FUNCTION IsDig(c$)
  IsDig = 0
  IF c$ >= "0" AND c$ <= "9" THEN IsDig = 1
END FUNCTION

' the first number on line j that ends after column f; note names (c4), track
' names (d1) and comments don't count
FUNCTION FindNum(j, f)
  LOCAL p, q, n, dt, a$, b$
  FindNum = 0
  IF LEFT$(L$(j), 2) = "//" THEN EXIT FUNCTION
  n = LEN(L$(j)) : p = 1
  DO WHILE p <= n
    IF IsDig(MID$(L$(j), p, 1)) THEN
      q = p
      DO WHILE IsDig(MID$(L$(j), q + 1, 1))
        q = q + 1
      LOOP
      ' ".2" is a number too
      dt = 0
      IF p > 1 THEN
        IF MID$(L$(j), p - 1, 1) = "." THEN dt = 1
      ENDIF
      IF dt THEN
        p = p - 1
      ELSEIF MID$(L$(j), q + 1, 1) = "." AND IsDig(MID$(L$(j), q + 2, 1)) THEN
        q = q + 2
        DO WHILE IsDig(MID$(L$(j), q + 1, 1))
          q = q + 1
        LOOP
      ENDIF
      a$ = " "
      IF p > 1 THEN a$ = MID$(L$(j), p - 1, 1)
      IF q > f AND INSTR("abcdefghijklmnopqrstuvwxyz_#", LCASE$(a$)) = 0 THEN
        NS = p - 1 : NN = q - p + 1
        IF a$ = "-" THEN
          b$ = " "
          IF p > 2 THEN b$ = MID$(L$(j), p - 2, 1)
          IF INSTR(" (<[,:", b$) > 0 THEN NS = NS - 1 : NN = NN + 1
        ENDIF
        FindNum = 1
        EXIT FUNCTION
      ENDIF
      p = q + 1
    ELSE
      p = p + 1
    ENDIF
  LOOP
END FUNCTION

' select the next number after column f, going round at the end; 0 if none
FUNCTION NextNum(f)
  LOCAL k, j, g
  NextNum = 0
  FOR k = 0 TO LCNT
    j = (CL + k) MOD LCNT
    g = 0
    IF k = 0 THEN g = f
    IF FindNum(j, g) THEN
      CL = j : CC = NS + NN : NDEC = 0 : IDIRTY = 2
      IF NUMM = 0 THEN NUMM = 1 : DrawSep
      NextNum = 1
      EXIT FUNCTION
    ENDIF
  NEXT
END FUNCTION

' d = 1 or -1. Whole numbers move by 1 (10 from 1000), big steps are 4, 50 or
' 500. Decimals move by 0.01, or their last digit if finer; a big step is 10 of
' those. Only a number written with a minus goes below 0; *n and /n stop at 1.
SUB ChangeNum(d, big)
  LOCAL s$, t$, f$, p, v, st, neg, lo
  s$ = MID$(L$(CL), NS + 1, NN)
  IF LEFT$(s$, 1) = "-" THEN neg = 1 : s$ = MID$(s$, 2)
  p = INSTR(s$, ".")
  IF p > 0 THEN
    f$ = MID$(s$, p + 1)
    NDEC = MAX(NDEC, MAX(LEN(f$), 2))
    DO WHILE LEN(f$) < NDEC
      f$ = f$ + "0"
    LOOP
    v = VAL(LEFT$(s$, p - 1) + f$)
    st = 1
    IF big THEN st = 10
  ELSE
    v = VAL(s$)
    st = 1
    IF v >= 1000 THEN st = 10
    IF big THEN
      st = 4
      IF v >= 100 THEN st = 50
      IF v >= 1000 THEN st = 500
    ENDIF
  ENDIF
  IF neg THEN v = -v
  v = v + d * st
  IF neg = 0 THEN
    IF NS > 0 AND p = 0 THEN
      t$ = MID$(L$(CL), NS, 1)
      IF t$ = "*" OR t$ = "/" THEN lo = 1
    ENDIF
    IF v < lo THEN v = lo
  ENDIF
  t$ = STR$(ABS(v))
  IF p > 0 THEN
    DO WHILE LEN(t$) <= NDEC
      t$ = "0" + t$
    LOOP
    t$ = LEFT$(t$, LEN(t$) - NDEC) + "." + RIGHT$(t$, NDEC)
    ' no trailing zeros, but always one decimal
    DO WHILE RIGHT$(t$, 1) = "0" AND MID$(t$, LEN(t$) - 1, 1) <> "."
      t$ = LEFT$(t$, LEN(t$) - 1)
    LOOP
  ENDIF
  IF v < 0 THEN t$ = "-" + t$
  IF LEN(L$(CL)) - NN + LEN(t$) > LW - 4 THEN EXIT SUB
  UndoMark CL, 1, 1, 4
  L$(CL) = LEFT$(L$(CL), NS) + t$ + MID$(L$(CL), NS + NN + 1)
  NN = LEN(t$) : CC = NS + NN : IDIRTY = MAX(IDIRTY, 1)
  IF PIECE THEN Touched
  IF LIVE THEN
    IF LPEND = 0 THEN LT0 = TIMER
    LPEND = 1 : LT1 = TIMER
  ENDIF
END SUB

' ---------------------------------------------------------------- piece view
' Keys of the piece view; returns 1 if the key was handled here.
FUNCTION PieceKey(c)
  PieceKey = 1
  IF c <> PGEN THEN PGEN = 0
  IF c <> 17 AND c <> 23 AND c <> 5 AND c <> 18 THEN SCK = 0
  SELECT CASE c
    CASE K_F1
      FireLines CL, CL
    CASE K_F2
      FirePara
    CASE K_F5, K_CENT
      FireAll
    CASE K_CUP
      LaneJump -1
    CASE K_CDN
      LaneJump 1
    CASE 19, K_F6
      SavePiece
    CASE 21, K_F10
      MarkLane "_"
    CASE 15
      MarkLane "S"
    CASE 4
      AskBrick "dice", STR$(CL)
    CASE 1
      KeepLane
    CASE 24
      AskBrick "rest", "-"
    CASE 25
      AskBrick "taste", "yes"
    CASE 22
      AskBrick "taste", "no"
    CASE 20
      IF IsScore() THEN SendCode "throw " + STR$(LaneNo())
    CASE 6
      IF IsScore() THEN SendCode "fill"
    CASE 16
      AskBrick "hist", "back"
    CASE 14
      AskBrick "hist", "next"
    CASE 11
      IF IsScore() THEN SCK = 1 : AddOut "store: Ctrl+Q W E R = scene A B C D", C_WARN
    CASE 17
      SceneKey 1
    CASE 23
      SceneKey 2
    CASE 5
      SceneKey 3
    CASE 18
      SceneKey 4
    CASE 7, K_F7
      AskGen c, "gen same"
    CASE 12, K_F8
      AskGen c, "gen like"
    CASE 2, K_F9
      AskGen c, "gen back"
    CASE 27
      PromptOn 1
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

' a generated score replaces the one on screen: ask for the key again if it has
' unsaved changes
SUB AskGen(c, g$)
  IF IsScore() = 0 THEN EXIT SUB
  IF PMOD AND PGEN <> c THEN
    AddOut "unsaved: Shift+F1 saves, same key goes on", C_WARN : PGEN = c
  ELSE
    PGEN = 0 : SendCode g$
  ENDIF
END SUB

SUB Touched
  HLOK = 0
  IF HN > 0 THEN HN = 0 : IDIRTY = 2 : IALL = 1
  IF PMOD = 0 THEN PMOD = 1 : SDIRTY = 1
END SUB

' ---------------------------------------------------------------- sliders, lanes
' a$ = "n k text": text takes the place of the n-th line that starts with its first k
' letters, or goes to the end
SUB SetLine(a$)
  LOCAL p, q, n, k, j, b$
  IF IsScore() = 0 THEN EXIT SUB
  p = INSTR(a$, " ") : q = INSTR(p + 1, a$, " ")
  IF p = 0 OR q = 0 THEN EXIT SUB
  n = VAL(LEFT$(a$, p - 1)) : k = VAL(MID$(a$, p + 1, q - p - 1)) : b$ = LEFT$(MID$(a$, q + 1), LW - 4)
  IF NUMM THEN NumOff
  FOR j = 0 TO LCNT - 1
    IF LEFT$(L$(j), k) = LEFT$(b$, k) THEN
      n = n - 1
      IF n = 0 THEN EXIT FOR
    ENDIF
  NEXT
  IF j >= LCNT THEN
    IF LCNT >= LMAX THEN AddOut "no room in the score", C_WARN : EXIT SUB
    j = LCNT
    UndoMark j, 0, 1, 8
    LCNT = LCNT + 1
  ELSE
    UndoMark j, 1, 1, 8
  ENDIF
  L$(j) = b$ : IDIRTY = 2
  IF j = CL THEN CC = MIN(CC, LEN(b$))
  IF PMOD = 0 THEN PMOD = 1 : SDIRTY = 1
  ' sent with the next pause, like a number that was changed
  IF LIVE THEN
    IF LPEND = 0 THEN LT0 = TIMER
    LPEND = 1 : LT1 = TIMER
  ENDIF
END SUB

' "// keep: kick bass": Ctrl+X leaves these lanes as they are. Ctrl+A puts the lane around
' the cursor into the line, or takes it out
SUB KeepLane
  LOCAL j, c, n, p, a$, b$, w$
  IF IsScore() = 0 THEN EXIT SUB
  j = CL
  DO
    c = 0
    DO WHILE MID$(L$(j), c + 1, 1) = " "
      c = c + 1
    LOOP
    n = LaneLabel(j, c)
    IF n > 0 OR j = 0 THEN EXIT DO
    j = j - 1
  LOOP
  IF n = 0 THEN AddOut "no lane here ($: or name:)", C_WARN : EXIT SUB
  a$ = LaneMark$(j)
  w$ = MID$(L$(j), c + 1 + LEN(a$), n - LEN(a$))
  a$ = "// keep:"
  j = FindLine(a$)
  IF j < 0 THEN
    b$ = " kick bass "
    IF w$ = "kick" OR w$ = "bass" THEN b$ = " "
  ELSE
    b$ = MID$(L$(j), 9) + " "
  ENDIF
  p = INSTR(b$, " " + w$ + " ")
  IF p > 0 THEN
    b$ = LEFT$(b$, p) + MID$(b$, p + LEN(w$) + 2)
  ELSE
    b$ = b$ + w$ + " "
  ENDIF
  DO WHILE RIGHT$(b$, 1) = " "
    b$ = LEFT$(b$, LEN(b$) - 1)
  LOOP
  SetLine "1 8 " + a$ + b$
  AddOut "keep:" + b$ + "   (Ctrl+X: new ones for the rest)", C_RES
END SUB

' which lane the cursor is in, from 1; 0 if none
FUNCTION LaneNo()
  LOCAL j, k
  FOR j = 0 TO CL
    IF IsLane(j) THEN k = k + 1
  NEXT
  LaneNo = k
END FUNCTION

' `tempo 130` was typed: the line "// tempo 120 ..." near the top gets the new number
SUB SetTempo(a$)
  LOCAL j, p, b$
  IF IsScore() = 0 THEN EXIT SUB
  FOR j = 0 TO MIN(LCNT - 1, 15)
    b$ = ""
    IF LEFT$(L$(j), 9) = "// tempo " THEN
      p = INSTR(10, L$(j), " ")
      b$ = "// tempo " + a$
      IF p > 0 THEN b$ = b$ + MID$(L$(j), p)
    ELSEIF LEFT$(L$(j), 18) = "// made for tempo " THEN
      b$ = "// tempo " + a$ + " (made for " + MID$(L$(j), 19) + ")"
    ENDIF
    IF b$ <> "" THEN
      IF b$ <> L$(j) AND LEN(b$) <= LW - 4 THEN
        IF NUMM THEN NumOff
        UndoMark j, 1, 1, 6
        L$(j) = b$
        IF j = CL THEN CC = MIN(CC, LEN(b$))
        IF PMOD = 0 THEN PMOD = 1 : SDIRTY = 1
        IDIRTY = 2
      ENDIF
      EXIT SUB
    ENDIF
  NEXT
END SUB

' a$ = "n old new": a knob on the Brick moved the n-th slider( of the score.
' Put the new value in, if the old one is still there.
SUB SetSlider(a$)
  LOCAL n, j, p, q, c, d, m, old$, b$
  IF IsScore() = 0 THEN EXIT SUB
  p = INSTR(a$, " ") : q = INSTR(p + 1, a$, " ")
  IF p = 0 OR q = 0 THEN EXIT SUB
  n = VAL(LEFT$(a$, p - 1)) : old$ = MID$(a$, p + 1, q - p - 1) : b$ = MID$(a$, q + 1)
  j = 0 : p = 0
  DO WHILE n > 0
    p = INSTR(p + 1, L$(j), "slider(")
    IF p > 0 THEN
      n = n - 1
    ELSE
      j = j + 1
      IF j >= LCNT THEN EXIT SUB
    ENDIF
  LOOP
  c = p + 6   ' columns from 0: just after the bracket
  DO WHILE MID$(L$(j), c + 1, 1) = " "
    c = c + 1
  LOOP
  IF MID$(L$(j), c + 1, LEN(old$)) <> old$ THEN EXIT SUB
  d = LEN(b$) - LEN(old$)
  IF LEN(L$(j)) + d > LW - 4 THEN EXIT SUB
  UndoMark j, 1, 1, 6
  L$(j) = LEFT$(L$(j), c) + b$ + MID$(L$(j), c + LEN(old$) + 1)
  IF j = CL THEN
    IF NUMM AND NS = c THEN
      NN = LEN(b$) : CC = NS + NN : NDEC = 0
    ELSEIF CC > c THEN
      CC = MAX(c, CC + d)
      IF NUMM THEN NS = NS + d
    ENDIF
  ENDIF
  FOR m = 0 TO HN - 1
    IF HL(m) = j AND HC(m) > c THEN HC(m) = HC(m) + d
  NEXT
  IF PMOD = 0 THEN PMOD = 1 : SDIRTY = 1
  IF IDIRTY = 0 AND j >= ITOPL AND j < ITOPL + IROWS THEN
    DrawRow j
    FOR m = 0 TO HN - 1
      IF HL(m) = j THEN DrawSpan j, HC(m), HW(m), 1
    NEXT
  ELSE
    IDIRTY = 2
  ENDIF
END SUB

' length of the lane label ("$", "bass") that starts line j at column c, 0 if none
FUNCTION LaneLabel(j, c)
  LOCAL p, a$
  LaneLabel = 0
  p = c + 1
  DO WHILE p <= LEN(L$(j))
    a$ = LCASE$(MID$(L$(j), p, 1))
    IF a$ = ":" THEN LaneLabel = p - c - 1 : EXIT FUNCTION
    IF INSTR("abcdefghijklmnopqrstuvwxyz_$0123456789", a$) = 0 THEN EXIT FUNCTION
    p = p + 1
  LOOP
END FUNCTION

' Strudel's own marks: _ before a lane's label mutes it, S plays only the lanes
' that have one. Puts the mark on the lane around the cursor, or takes it off.
SUB MarkLane(m$)
  LOCAL j, c, n
  IF IsScore() = 0 THEN EXIT SUB
  j = CL
  DO
    c = 0
    DO WHILE MID$(L$(j), c + 1, 1) = " "
      c = c + 1
    LOOP
    n = LaneLabel(j, c)
    IF n > 0 OR j = 0 THEN EXIT DO
    j = j - 1
  LOOP
  IF n = 0 THEN AddOut "no lane here ($: or name:)", C_WARN ELSE MarkAt j, m$, "live"
END SUB

' the same for the lane that starts on line j; k$: see SendScore
SUB MarkAt(j, m$, k$)
  IF LaneMark$(j) = m$ THEN SetMark j, "", 5 ELSE SetMark j, m$, 5
  IF LIVE THEN SendScore k$
END SUB

' give the lane on line j the mark "_", "S" or none; g: see UndoMark, 0 = no undo
SUB SetMark(j, m$, g)
  LOCAL c, n, d, o$
  o$ = LaneMark$(j)
  IF o$ = m$ THEN EXIT SUB
  DO WHILE MID$(L$(j), c + 1, 1) = " "
    c = c + 1
  LOOP
  d = LEN(m$) - LEN(o$)
  IF LEN(L$(j)) + d > LW - 4 THEN EXIT SUB
  IF g THEN UndoMark j, 1, 1, g
  L$(j) = LEFT$(L$(j), c) + m$ + MID$(L$(j), c + LEN(o$) + 1)
  IF j = CL AND CC > c THEN
    CC = MAX(c, CC + d)
    IF NUMM THEN NS = NS + d
  ENDIF
  IDIRTY = 2
  Touched
END SUB

' ---------------------------------------------------------------- scenes
' Which lanes play, kept in the score as "// scene A: 1 2 5".
SUB SceneKey(n)
  LOCAL a$, b$, w$, j, k, g, solo
  IF IsScore() = 0 THEN SCK = 0 : EXIT SUB
  a$ = "// scene " + CHR$(64 + n) + ":"
  IF SCK THEN
    SCK = 0
    FOR j = 0 TO LCNT - 1
      IF LaneMark$(j) = "S" THEN solo = 1
    NEXT
    b$ = a$
    FOR j = 0 TO LCNT - 1
      IF IsLane(j) THEN
        k = k + 1
        IF (solo = 1 AND LaneMark$(j) = "S") OR (solo = 0 AND LaneMark$(j) <> "_") THEN b$ = b$ + " " + STR$(k)
      ENDIF
    NEXT
    j = FindLine(a$)
    IF j < 0 THEN
      IF LCNT >= LMAX THEN AddOut "no room for a scene", C_WARN : EXIT SUB
      j = LCNT
      UndoMark j, 0, 1, 8
      LCNT = LCNT + 1
    ELSE
      UndoMark j, 1, 1, 8
    ENDIF
    L$(j) = b$ : IDIRTY = 2
    Touched
    AddOut MID$(b$, 4) + " stored", C_RES
    EXIT SUB
  ENDIF
  j = FindLine(a$)
  IF j < 0 THEN AddOut "no scene " + CHR$(64 + n) + " yet: Ctrl+K, then this key", C_WARN : EXIT SUB
  w$ = MID$(L$(j), LEN(a$) + 1) + " "
  g = 5
  FOR j = 0 TO LCNT - 1
    IF IsLane(j) THEN
      k = k + 1 : b$ = LaneMark$(j)
      IF INSTR(w$, " " + STR$(k) + " ") THEN SetMark j, "", g ELSE SetMark j, "_", g
      ' the other lanes are undone together with the first
      IF LaneMark$(j) <> b$ THEN g = 7
    ENDIF
  NEXT
  AddOut MID$(a$, 4, 7), C_RES
  IF LIVE THEN SendScore "scene"
END SUB

' the line that starts with a$, -1 if none
FUNCTION FindLine(a$)
  LOCAL j
  FindLine = -1
  FOR j = 0 TO LCNT - 1
    IF LEFT$(L$(j), LEN(a$)) = a$ THEN FindLine = j : EXIT FUNCTION
  NEXT
END FUNCTION

FUNCTION IsLane(j)
  LOCAL c
  IsLane = 0
  DO WHILE MID$(L$(j), c + 1, 1) = " "
    c = c + 1
  LOOP
  IF LaneLabel(j, c) > 0 THEN IsLane = 1
END FUNCTION

' ---------------------------------------------------------------- undo
' Call before a change: the k lines from j on become m lines. g is the kind:
' 1 typing, 2 backspace, 3 delete, 4 number, 5 lanes, 6 slider, 7 goes with the one
' before, 8 other. Changes of kind 1 to 4 on one line within 2 s are one step.
SUB UndoMark(j, k, m, g)
  LOCAL n, t
  IF UCNT > 0 AND k = 1 AND m = 1 AND (g <= 4 OR g = 6) THEN
    t = (UTOP + UMX - 1) MOD UMX
    IF UG(t) = g AND UJ(t) = j AND UM(t) = 1 AND (g = 6 OR TIMER - UTM < 2000) THEN UTM = TIMER : EXIT SUB
  ENDIF
  UTM = TIMER
  IF k > USL THEN UCNT = 0 : UUSED = 0 : EXIT SUB
  DO WHILE UCNT = UMX OR UUSED + k > USL
    t = (UTOP + UMX - UCNT) MOD UMX
    UUSED = UUSED - UK(t) : UCNT = UCNT - 1
  LOOP
  UJ(UTOP) = j : UK(UTOP) = k : UM(UTOP) = m : UG(UTOP) = g : UP(UTOP) = USLOT
  UX(UTOP) = CL : UY(UTOP) = CC
  FOR n = 0 TO k - 1
    UL$(USLOT) = L$(j + n) : USLOT = (USLOT + 1) MOD USL
  NEXT
  UUSED = UUSED + k : UCNT = UCNT + 1 : UTOP = (UTOP + 1) MOD UMX
END SUB

SUB Undo
  LOCAL n, g, snd
  IF UCNT = 0 THEN AddOut "nothing to undo", C_WARN : EXIT SUB
  IF NUMM THEN NumOff
  DO
    UTOP = (UTOP + UMX - 1) MOD UMX : UCNT = UCNT - 1
    g = UG(UTOP)
    Resize UJ(UTOP), UM(UTOP), UK(UTOP)
    FOR n = 0 TO UK(UTOP) - 1
      L$(UJ(UTOP) + n) = UL$((UP(UTOP) + n) MOD USL)
    NEXT
    USLOT = UP(UTOP) : UUSED = UUSED - UK(UTOP)
    IF g >= 4 AND g <= 7 THEN snd = 1
  LOOP UNTIL g <> 7 OR UCNT = 0
  CL = MIN(UX(UTOP), LCNT - 1) : CC = MIN(UY(UTOP), LEN(L$(CL)))
  IDIRTY = 2 : SDIRTY = 1
  IF PIECE THEN
    Touched
    ' what changed the sound by itself also does so on the way back
    IF LIVE AND snd THEN SendScore "live"
  ENDIF
END SUB

' make room: the m lines from j on become k lines (to be filled in)
SUB Resize(j, m, k)
  LOCAL n, d
  d = k - m
  IF d > 0 THEN
    FOR n = LCNT - 1 TO j + m STEP -1 : L$(n + d) = L$(n) : NEXT
  ELSEIF d < 0 THEN
    FOR n = j + m TO LCNT - 1 : L$(n + d) = L$(n) : NEXT
    FOR n = LCNT + d TO LCNT - 1 : L$(n) = "" : NEXT
  ENDIF
  LCNT = LCNT + d
  IF LCNT < 1 THEN LCNT = 1 : L$(0) = ""
END SUB

' ---------------------------------------------------------------- the Brick's help
' a$ = "dice" (a new lane around the cursor) or "hist" (b$ = back or next version):
' the Brick gets the score as it is now
SUB AskBrick(a$, b$)
  LOCAL j
  IF IsScore() = 0 THEN EXIT SUB
  PRINT CHR$(RS); "C"; a$; " "; PNAME$; " "; b$;
  FOR j = 0 TO LCNT - 1 : PRINT CHR$(10); L$(j); : NEXT
  PRINT CHR$(US);
END SUB

SUB SetLayout(m)
  LOCAL r
  PIECE = m
  IF m THEN
    ITOP = 1 : IROWS = 17 : SEPROW = 18 : OTOP = 19 : OROWS = 6 : BLOCKMODE = 1 : QDIRTY = 1
  ELSE
    OTOP = 1 : OROWS = 18 : SEPROW = 19 : ITOP = 20 : IROWS = 6 : BLOCKMODE = 0
  ENDIF
  CLS C_BG
  FOR r = 0 TO ORMAX - 1 : SHOWN(r) = -2 : NEXT
  SCRB = 0 : ODIRTY = 1 : IDIRTY = 2 : SDIRTY = 1 : ITOPL = 0 : IALL = 1
  DrawSep
END SUB

SUB LeavePiece
  ClearInput : PNAME$ = "" : PMOD = 0 : Q$ = "" : QC = 0 : QON = 0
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

' k$ = "play", "live" (a change made while it plays: mutes wait for the bar) or
' "hold" (at once) or "scene" (like live, and it ends a song)
SUB SendScore(k$)
  LOCAL j
  LPEND = 0
  HLOK = IsScore()
  PRINT CHR$(RS); "Cpiece";
  IF IsScore() THEN PRINT " "; PNAME$; " "; k$;
  FOR j = 0 TO LCNT - 1 : PRINT CHR$(10); L$(j); : NEXT
  PRINT CHR$(US);
END SUB

' the whole piece: the Brick plays every line, and tracks not in it stop
SUB FireAll
  SendScore "play"
  IF IsScore() THEN LIVE = 1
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
  HistAdd s$
END SUB

SUB HistAdd(s$)
  LOCAL j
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

' ---------------------------------------------------------------- command line
' Esc goes from the score or piece to the command line below it, and back
SUB PromptOn(m)
  IF NUMM THEN NumOff
  QON = m : QW = 0 : QDIRTY = 1 : HPOS = HCNT
  IDIRTY = MAX(IDIRTY, 1)
  DrawSep
END SUB

' Keys of the command line; returns 1 if the key was handled here. The others (F keys,
' Ctrl+S, scenes, ...) do the same as in the score.
FUNCTION PromptKey(c)
  PromptKey = 1
  IF c <> 13 AND c <> K_CENT THEN QW = 0
  SELECT CASE c
    CASE 27
      PromptOn 0
    CASE 9
      IF WantsTab(Q$) THEN
        PRINT CHR$(RS); "Q"; Q$; CHR$(US)
      ELSE
        ' back to the score, on to its next number
        PromptOn 0 : PromptKey = 0
      ENDIF
    CASE 13, K_CENT
      PromptSend
    CASE 8
      IF QC > 0 THEN Q$ = LEFT$(Q$, QC - 1) + MID$(Q$, QC + 1) : QC = QC - 1
    CASE 127
      Q$ = LEFT$(Q$, QC) + MID$(Q$, QC + 2)
    CASE K_LT
      QC = MAX(0, QC - 1)
    CASE K_RT
      QC = MIN(LEN(Q$), QC + 1)
    CASE K_CLT
      DO WHILE QC > 0
        QC = QC - 1
        IF QC = 0 THEN EXIT DO
        IF MID$(Q$, QC, 1) = " " AND MID$(Q$, QC + 1, 1) <> " " THEN EXIT DO
      LOOP
    CASE K_CRT
      DO WHILE QC < LEN(Q$)
        QC = QC + 1
        IF MID$(Q$, QC, 1) = " " AND MID$(Q$, QC + 1, 1) <> " " THEN EXIT DO
      LOOP
    CASE K_HOME
      QC = 0
    CASE K_END
      QC = LEN(Q$)
    CASE K_UP
      PromptHist -1
    CASE K_DN
      PromptHist 1
    CASE K_PGUP
      ScrollOut 1
    CASE K_PGDN
      ScrollOut -1
    CASE 32 TO 126
      IF LEN(Q$) < LW - 4 THEN Q$ = LEFT$(Q$, QC) + CHR$(c) + MID$(Q$, QC + 1) : QC = QC + 1
    CASE ELSE
      PromptKey = 0
  END SELECT
  QDIRTY = 1
END FUNCTION

' Tab after open or gen asks the Brick to complete the name (a Q frame); it answers with
' the line (E) and, if several fit, their names
FUNCTION WantsTab(s$)
  LOCAL w$
  w$ = FIELD$(s$, 1, " ")
  WantsTab = (w$ = "open" OR w$ = "gen")
END FUNCTION

' earlier commands; blocks of several lines don't fit here
SUB PromptHist(d)
  LOCAL p
  p = HPOS
  DO
    p = p + d
    IF p < 0 OR p > HCNT THEN EXIT SUB
    IF p = HCNT THEN EXIT DO
    IF INSTR(H$(p), CHR$(10)) = 0 AND LEN(H$(p)) <= LW - 4 THEN EXIT DO
  LOOP
  HPOS = p
  IF p = HCNT THEN Q$ = "" ELSE Q$ = H$(p)
  QC = LEN(Q$)
END SUB

SUB PromptSend
  LOCAL a$, b$
  a$ = Q$
  DO WHILE LEFT$(a$, 1) = " "
    a$ = MID$(a$, 2)
  LOOP
  DO WHILE RIGHT$(a$, 1) = " "
    a$ = LEFT$(a$, LEN(a$) - 1)
  LOOP
  IF a$ = "" THEN EXIT SUB
  b$ = FIELD$(a$, 1, " ")
  ' these take the score off the screen
  IF PMOD AND QW = 0 AND (a$ = "close" OR b$ = "open" OR b$ = "gen") THEN
    AddOut "unsaved: Shift+F1 saves, Enter goes on", C_WARN : QW = 1
    EXIT SUB
  ENDIF
  QW = 0
  IF a$ = "close" THEN LeavePiece : EXIT SUB
  ' after these, changes in the score must not start it again
  IF a$ = CMD_HUSH$ OR a$ = CMD_STOP$ THEN LIVE = 0 : LPEND = 0
  SendCode a$
  HistAdd a$
  Q$ = "" : QC = 0 : HPOS = HCNT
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

' MMBasic reads the battery over the same wires as the keys, and may lose a key
' pressed at that moment: so once a minute, and not while somebody types
SUB ReadBat
  LOCAL b = -1, g = 0
  ON ERROR SKIP 1
  b = MM.INFO(BATTERY)
  ON ERROR SKIP 1
  g = MM.INFO(CHARGING)
  ON ERROR CLEAR
  IF b < 0 OR b > 100 THEN b = -1
  IF b <> BAT OR g <> CHRG THEN BAT = b : CHRG = g : SDIRTY = 1
  BATT = TIMER
END SUB

SUB SendHello
  PRINT CHR$(RS); "Hpicoterm "; VER$; " mm"; MMV$; " kb"; KBV$; " bat"; STR$(BAT); CHR$(US);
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
  LOCAL r, n, y, fg, bk
  FOR r = 0 TO OROWS - 1
    n = OCNT - SCRB - OROWS + r
    IF n < 0 OR n < OCNT - OMAX THEN n = -1
    IF SHOWN(r) <> n THEN
      y = (OTOP + r) * FH
      IF n < 0 THEN
        TEXT 0, y, SPACE$(COLS), "LT", 1, 1, C_OUT, C_BG
      ELSE
        fg = OC(n MOD OMAX) : bk = C_BG
        IF AMBER AND fg = C_ERR THEN fg = C_BG : bk = C_ERR
        TEXT 0, y, O$(n MOD OMAX) + SPACE$(COLS - LEN(O$(n MOD OMAX))), "LT", 1, 1, fg, bk
      ENDIF
      SHOWN(r) = n
    ENDIF
  NEXT
  ODIRTY = 0
END SUB

SUB DrawStatus
  LOCAL s$, b$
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
  ' right: the battery (+ = charging), and the host only if it's missing
  IF BAT >= 0 THEN
    b$ = STR$(BAT) + "%"
    IF CHRG THEN
      b$ = b$ + "+"
    ELSEIF BAT <= 15 THEN
      b$ = "LOW " + b$
    ENDIF
    IF HOST$ = "--" THEN b$ = "no host " + STR$(BAT) + "%"
  ELSE
    b$ = "host:" + HOST$
  ENDIF
  s$ = LEFT$(LEFT$(s$, COLS - 12) + SPACE$(12), COLS - 12) + RIGHT$(SPACE$(12) + b$ + " ", 12)
  TEXT 0, 0, s$, "LT", 1, 1, C_BART, C_BAR
  SDIRTY = 0
END SUB

SUB DrawSep
  LOCAL s$
  IF PIECE THEN s$ = "F1line F2para F5all sF1save Esc shell" ELSE s$ = "F1 blk F2 run F3 stop F4 hush F5 clr"
  IF PIECE AND IsScore() THEN s$ = "F5play F4hush sF1save ^Zundo Esc shell"
  IF QON THEN s$ = "Enter runs  up: earlier  Esc: score"
  IF NUMM THEN s$ = "NUM arrows change, Tab next, Esc done"
  TEXT 0, SEPROW * FH, LEFT$(s$ + SPACE$(COLS), COLS), "LT", 1, 1, C_DIM, C_SEP
END SUB

SUB DrawPrompt
  LOCAL off, s$, c$
  QDIRTY = 0
  IF PIECE = 0 THEN EXIT SUB
  IF QON AND QC >= IW THEN off = QC - IW + 1
  s$ = MID$(Q$, off + 1, IW)
  IF QON THEN
    TEXT 0, PROW * FH, "> " + s$ + SPACE$(IW - LEN(s$)), "LT", 1, 1, C_IN, C_BG
    c$ = MID$(Q$, QC + 1, 1)
    IF c$ = "" THEN c$ = " "
    TEXT (2 + QC - off) * 8, PROW * FH, c$, "LT", 1, 1, C_BG, C_CUR
  ELSE
    TEXT 0, PROW * FH, "> " + s$ + SPACE$(IW - LEN(s$)), "LT", 1, 1, C_MUTE, C_BG
  ENDIF
END SUB

SUB DrawRow(j)
  ' input row for buffer line j, with horizontal scroll on the cursor line
  LOCAL off, y, n, p$
  y = (ITOP + j - ITOPL) * FH
  IF PIECE THEN
    p$ = "  "
  ELSEIF j = 0 THEN
    p$ = "> "
  ELSE
    p$ = ". "
  ENDIF
  off = RowOff(j)
  n = MAX(0, MIN(IW, LEN(L$(j)) - off))
  TEXT 0, y, p$, "LT", 1, 1, C_IN, C_BG
  IF n > 0 THEN DrawText j, off, n, 16, y
  IF n < IW THEN TEXT (2 + n) * 8, y, SPACE$(IW - n), "LT", 1, 1, C_IN, C_BG
  IF j = CL THEN DrawCursor
END SUB

' n characters of line j after the first f, in their colours
SUB DrawText(j, f, n, x, y)
  LOCAL t, q, e, a, b, col
  col = C_IN
  IF PIECE THEN
    IF LEFT$(L$(j), 1) = "_" THEN
      col = C_MUTE
    ELSEIF LEFT$(L$(j), 2) = "//" THEN
      col = C_DIM
    ELSEIF IsScore() THEN
      t = j MOD TMX
      IF TS$(t) <> L$(j) THEN Syntax j, t
      q = 0
      FOR e = 1 TO LEN(TR$(t)) - 1 STEP 2
        a = MAX(q, f) : q = q + ASC(MID$(TR$(t), e + 1, 1)) : b = MIN(q, f + n)
        IF b > a THEN TEXT x + (a - f) * 8, y, MID$(L$(j), a + 1, b - a), "LT", 1, 1, SY(ASC(MID$(TR$(t), e, 1)) - 1), C_BG
        IF q >= f + n THEN EXIT FOR
      NEXT
      EXIT SUB
    ELSEIF LEFT$(L$(j), 6) = "scene " THEN
      col = C_WARN
    ENDIF
  ENDIF
  TEXT x, y, MID$(L$(j), f + 1, n), "LT", 1, 1, col, C_BG
END SUB

' split line j of a score into coloured runs, kept in slot t
SUB Syntax(j, t)
  LOCAL p, q, n, m, kd, lk, ln, z$, c$, w$
  z$ = L$(j) : n = LEN(z$) : p = 1 : lk = 0 : ln = 0 : w$ = ""
  DO WHILE p <= n
    c$ = MID$(z$, p, 1) : q = p + 1 : kd = 0
    IF c$ = CHR$(34) OR c$ = "'" OR c$ = "`" THEN
      q = INSTR(p + 1, z$, c$) + 1 : kd = 2
      IF q = 1 THEN q = n + 1
    ELSEIF c$ = "/" AND MID$(z$, p + 1, 1) = "/" THEN
      q = n + 1 : kd = 5
    ELSEIF IsDig(c$) OR (c$ = "." AND IsDig(MID$(z$, p + 1, 1))) THEN
      kd = 3
      DO WHILE q <= n
        IF INSTR("0123456789.", MID$(z$, q, 1)) = 0 THEN EXIT DO
        q = q + 1
      LOOP
    ELSEIF INSTR(WORDC$, c$) OR (c$ = "." AND p < n) THEN
      DO WHILE q <= n
        IF INSTR(WORDC$, MID$(z$, q, 1)) = 0 THEN EXIT DO
        q = q + 1
      LOOP
      ' ".lpf(" is one run, to draw faster
      IF MID$(z$, q, 1) = "(" THEN kd = 1 : q = q + 1
      IF p = 1 AND MID$(z$, q, 1) = ":" THEN kd = 4 : q = q + 1
    ENDIF
    DO WHILE MID$(z$, q, 1) = " "
      q = q + 1
    LOOP
    ' join it to the run before if it has the same colour
    m = q - p
    IF kd = lk THEN
      ln = ln + m
    ELSE
      IF ln > 0 THEN w$ = w$ + CHR$(lk + 1) + CHR$(ln)
      lk = kd : ln = m
    ENDIF
    p = q
  LOOP
  IF ln > 0 THEN w$ = w$ + CHR$(lk + 1) + CHR$(ln)
  TR$(t) = w$ : TS$(t) = z$
END SUB

FUNCTION RowOff(j)
  RowOff = 0
  IF j = CL AND CC >= IW THEN RowOff = CC - IW + 1
END FUNCTION

SUB DrawCursor
  LOCAL y, off, s$
  IF QON THEN EXIT SUB
  y = (ITOP + CL - ITOPL) * FH : off = RowOff(CL)
  IF NUMM THEN
    TEXT (2 + NS - off) * 8, y, MID$(L$(CL), NS + 1, NN), "LT", 1, 1, C_BG, C_WARN
  ELSE
    s$ = MID$(L$(CL), CC + 1, 1)
    IF s$ = "" THEN s$ = " "
    TEXT (2 + CC - off) * 8, y, s$, "LT", 1, 1, C_BG, C_CUR
  ENDIF
END SUB

SUB DrawInput
  LOCAL r, tp, m, v$
  IF PIECE AND IDIRTY = 2 THEN SDIRTY = 1
  tp = ITOPL
  ' a piece scrolls by some lines at once: drawing all rows is slow
  m = 0
  IF PIECE THEN m = 5
  IF CL < ITOPL THEN ITOPL = MAX(0, CL - m)
  IF CL > ITOPL + IROWS - 1 THEN ITOPL = MAX(0, MIN(CL, MAX(CL - IROWS + 1, MIN(LCNT - IROWS, CL - IROWS + 1 + m))))
  IF IDIRTY = 1 AND ITOPL = tp AND IALL = 0 THEN
    DrawRow CL : RW$(CL - ITOPL) = CHR$(RowOff(CL) + 1) + CHR$(CL + 1) + L$(CL)
  ELSE
    ' only the rows that differ, and those the cursor left and came to
    FOR r = 0 TO IROWS - 1
      IF ITOPL + r < LCNT THEN
        v$ = CHR$(RowOff(ITOPL + r) + 1) + CHR$(ITOPL + r + 1) + L$(ITOPL + r)
        IF IALL OR r = CROW OR ITOPL + r = CL OR RW$(r) <> v$ OR PIECE = 0 THEN DrawRow ITOPL + r
      ELSE
        v$ = ""
        IF IALL OR r = CROW OR RW$(r) <> "" THEN TEXT 0, (ITOP + r) * FH, SPACE$(COLS), "LT", 1, 1, C_IN, C_BG
      ENDIF
      RW$(r) = v$
    NEXT
    IALL = 0
  ENDIF
  CROW = CL - ITOPL
  FOR r = 0 TO HN - 1 : DrawSpan HL(r), HC(r), HW(r), 1 : NEXT
  IDIRTY = 0
END SUB
