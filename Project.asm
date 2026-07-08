; ============================================================
;  BRICK BREAKER  -  x86 MASM Assembly  (Irvine32 Edition)
;
;  Controls:  A / Left  arrow = move paddle left
;             D / Right arrow = move paddle right
;             Q              = quit
;
;  Changes from original:
;    - BRICK_START_X moved to 10 to center the 60-char grid
;      in the 80-column console  ( (80-60)/2 = 10 )
;    - Paddle moves 3 steps per keypress instead of 2
; ============================================================

INCLUDE Irvine32.inc

; ---------- screen layout -----------------------------------
SCREEN_W      EQU  80
SCREEN_H      EQU  25
PADDLE_ROW    EQU  22
HUD_ROW       EQU  24

; ---------- brick layout ------------------------------------
BRICK_ROWS    EQU  4
BRICK_COLS    EQU  10
BRICK_W       EQU  6           ; chars per brick cell (5 visible + 1 gap)
BRICK_H       EQU  2           ; rows per brick cell
BRICK_START_X EQU  10          ; centered: (80 - 60) / 2 = 10
BRICK_START_Y EQU  2

; ---------- paddle ------------------------------------------
PADDLE_LEN    EQU  8
PADDLE_CHAR   EQU  0CDh

; ---------- ball --------------------------------------------
BALL_CHAR     EQU  'O'

; ---------- timing ------------------------------------------
DELAY_MS      EQU  60

; ---------- colors ------------------------------------------
COLOR_BALL    EQU  0Fh
COLOR_PADDLE  EQU  0Bh
COLOR_BRICK_R EQU  0Ch
COLOR_BRICK_Y EQU  0Eh
COLOR_SCORE   EQU  0Ah
COLOR_BORDER  EQU  08h
COLOR_DEFAULT EQU  07h

; ============================================================
.DATA

ballX         BYTE  40
ballY         BYTE  12
ballDX        SBYTE 1
ballDY        SBYTE -1
oldBallX      BYTE  40
oldBallY      BYTE  12

paddleX       BYTE  36

score         DWORD 0
lives         BYTE  3
gameOver      BYTE  0          ; 0=playing  1=game over  2=win

bricks        BYTE  BRICK_ROWS * BRICK_COLS DUP(1)
totalBricks   BYTE  BRICK_ROWS * BRICK_COLS

scoreMsg      BYTE  "SCORE: ", 0
livesMsg      BYTE  "   LIVES: ", 0
gameOverMsg   BYTE  "  GAME OVER!  Press Q to quit.  ", 0
winMsg        BYTE  "  YOU WIN!    Press Q to quit.  ", 0
titleMsg      BYTE  " BRICK BREAKER  [A/D=move]  [Q=quit] ", 0

hideCursor    CONSOLE_CURSOR_INFO <1, FALSE>
showCursor    CONSOLE_CURSOR_INFO <1, TRUE>
conHandle     DWORD 0

brickScrX     DWORD 0
brickScrY     DWORD 0

; ============================================================
.CODE

; ============================================================
main PROC
    INVOKE GetStdHandle, -11
    mov    conHandle, eax
    INVOKE SetConsoleCursorInfo, conHandle, ADDR hideCursor

    call   Clrscr
    call   DrawBorder
    call   DrawAllBricks       ; draw bricks once at start

GameLoop:
    movzx  eax, gameOver
    test   eax, eax
    jnz    ShowEndScreen

    call   ReadInput
    call   UpdateBall
    call   DrawPaddle
    call   DrawBall
    call   DrawHUD

    mov    eax, DELAY_MS
    call   Delay
    jmp    GameLoop

ShowEndScreen:
    call   DrawEndScreen

WaitQuit:
    call   ReadChar
    cmp    al, 'q'
    je     Quit
    cmp    al, 'Q'
    je     Quit
    jmp    WaitQuit

Quit:
    INVOKE SetConsoleCursorInfo, conHandle, ADDR showCursor
    call   Clrscr
    exit
main ENDP

; ============================================================
;  DrawBorder - title bar at top, border line at bottom
; ============================================================
DrawBorder PROC
    mov    eax, COLOR_BORDER
    call   SetTextColor

    mov    dh, 0
    mov    dl, 0
    call   Gotoxy
    mov    edx, OFFSET titleMsg
    call   WriteString

    mov    dh, SCREEN_H - 1
    mov    dl, 0
    call   Gotoxy
    mov    ecx, SCREEN_W
BorderLoop:
    mov    al, 0CDh
    call   WriteChar
    loop   BorderLoop

    ret
DrawBorder ENDP

; ============================================================
;  DrawAllBricks
;  Brick look: [===] + 1 space gap
;
;  FIX: all mul instructions are done BEFORE loading dl/dh
;  because mul ecx clobbers edx, which would corrupt the
;  screen coordinates if we loaded them too early.
;
;  col position = BRICK_START_X + col * BRICK_W
;  row position = BRICK_START_Y + row * BRICK_H
; ============================================================
DrawAllBricks PROC
    mov    esi, 0              ; esi = row counter

BrickRowLoop:
    cmp    esi, BRICK_ROWS
    jge    BrickRowDone

    ; set color for this row
    test   esi, 1
    jnz    BrickYellow
    mov    eax, COLOR_BRICK_R
    jmp    BrickSetColor
BrickYellow:
    mov    eax, COLOR_BRICK_Y
BrickSetColor:
    call   SetTextColor

    mov    edi, 0             ; edi = col counter

BrickColLoop:
    cmp    edi, BRICK_COLS
    jge    BrickNextRow

    ; compute screen col -> brickScrX (do mul BEFORE touching dl/dh)
    mov    eax, edi
    mov    ecx, BRICK_W
    mul    ecx
    add    eax, BRICK_START_X
    mov    brickScrX, eax

    ; compute screen row -> brickScrY (do mul BEFORE touching dl/dh)
    mov    eax, esi
    mov    ecx, BRICK_H
    mul    ecx
    add    eax, BRICK_START_Y
    mov    brickScrY, eax

    ; NOW safe to load dl/dh - no more muls until after Gotoxy
    mov    eax, brickScrX
    mov    dl, al
    mov    eax, brickScrY
    mov    dh, al
    call   Gotoxy

    ; check brick alive or dead
    mov    eax, esi
    mov    ecx, BRICK_COLS
    mul    ecx                 ; edx clobbered here but Gotoxy already done
    add    eax, edi
    mov    bl, bricks[eax]

    cmp    bl, 1
    jne    BrickDrawEmpty

    ; alive: restore color (mul above may have affected flags)
    test   esi, 1
    jnz    BrickColorY2
    mov    eax, COLOR_BRICK_R
    jmp    BrickColorSet2
BrickColorY2:
    mov    eax, COLOR_BRICK_Y
BrickColorSet2:
    call   SetTextColor

    ; draw [===]
    mov    al, '['
    call   WriteChar
    mov    al, '='
    call   WriteChar
    mov    al, '='
    call   WriteChar
    mov    al, '='
    call   WriteChar
    mov    al, ']'
    call   WriteChar
    jmp    BrickDrawGap

BrickDrawEmpty:
    ; dead: erase with 5 spaces
    mov    eax, COLOR_DEFAULT
    call   SetTextColor
    mov    al, ' '
    call   WriteChar
    call   WriteChar
    call   WriteChar
    call   WriteChar
    call   WriteChar

BrickDrawGap:
    ; 1 space gap between bricks
    mov    eax, COLOR_DEFAULT
    call   SetTextColor
    mov    al, ' '
    call   WriteChar

    ; restore row color for next col
    test   esi, 1
    jnz    BrickRestoreY
    mov    eax, COLOR_BRICK_R
    jmp    BrickRestoreColor
BrickRestoreY:
    mov    eax, COLOR_BRICK_Y
BrickRestoreColor:
    call   SetTextColor

    inc    edi
    jmp    BrickColLoop

BrickNextRow:
    inc    esi
    jmp    BrickRowLoop

BrickRowDone:
    ret
DrawAllBricks ENDP

; ============================================================
;  DrawPaddle
; ============================================================
DrawPaddle PROC
    ; erase entire paddle row
    mov    eax, COLOR_DEFAULT
    call   SetTextColor
    mov    dh, PADDLE_ROW
    mov    dl, 0
    call   Gotoxy
    mov    ecx, SCREEN_W
PaddleEraseLoop:
    mov    al, ' '
    call   WriteChar
    loop   PaddleEraseLoop

    ; draw paddle at current position
    mov    eax, COLOR_PADDLE
    call   SetTextColor
    mov    dh, PADDLE_ROW
    mov    dl, paddleX
    call   Gotoxy
    mov    ecx, PADDLE_LEN
PaddleDrawLoop:
    mov    al, PADDLE_CHAR
    call   WriteChar
    loop   PaddleDrawLoop

    ret
DrawPaddle ENDP

; ============================================================
;  DrawBall - erase old position then draw at new position
; ============================================================
DrawBall PROC
    ; erase old ball (prevents ghost trail)
    mov    eax, COLOR_DEFAULT
    call   SetTextColor
    mov    dh, oldBallY
    mov    dl, oldBallX
    call   Gotoxy
    mov    al, ' '
    call   WriteChar

    ; draw ball at new position
    mov    eax, COLOR_BALL
    call   SetTextColor
    mov    dh, ballY
    mov    dl, ballX
    call   Gotoxy
    mov    al, BALL_CHAR
    call   WriteChar

    ; save current position for next frame
    mov    al, ballX
    mov    oldBallX, al
    mov    al, ballY
    mov    oldBallY, al

    ret
DrawBall ENDP

; ============================================================
;  DrawHUD - score and lives on bottom row
; ============================================================
DrawHUD PROC
    mov    eax, COLOR_SCORE
    call   SetTextColor
    mov    dh, HUD_ROW
    mov    dl, 1
    call   Gotoxy
    mov    edx, OFFSET scoreMsg
    call   WriteString
    mov    eax, score
    call   WriteDec
    mov    edx, OFFSET livesMsg
    call   WriteString
    movzx  eax, lives
    call   WriteDec
    ret
DrawHUD ENDP

; ============================================================
;  ReadInput - non-blocking keyboard handler
;
;  Paddle moves 3 steps per keypress (up from 2) to give
;  a noticeably faster, more responsive feel.
;  Each step has its own boundary check so the paddle never
;  goes out of screen bounds.
;
;  ReadKey: ZF=1 = no key waiting
;           AL=0 = extended key, check AH for scan code
;  Left arrow  scan code = 4Bh
;  Right arrow scan code = 4Dh
; ============================================================
ReadInput PROC
    call   ReadKey
    jz     ReadInputDone

    cmp    al, 0
    je     CheckArrowKeys

    cmp    al, 'a'
    je     DoMoveLeft
    cmp    al, 'A'
    je     DoMoveLeft
    cmp    al, 'd'
    je     DoMoveRight
    cmp    al, 'D'
    je     DoMoveRight
    cmp    al, 'q'
    je     DoQuit
    cmp    al, 'Q'
    je     DoQuit
    jmp    ReadInputDone

CheckArrowKeys:
    cmp    ah, 4Bh
    je     DoMoveLeft
    cmp    ah, 4Dh
    je     DoMoveRight
    jmp    ReadInputDone

DoMoveLeft:
    ; step 1
    movzx  eax, paddleX
    cmp    eax, 1
    jle    ReadInputDone
    dec    paddleX
    ; step 2
    movzx  eax, paddleX
    cmp    eax, 1
    jle    ReadInputDone
    dec    paddleX
    ; step 3  ← increased speed
    movzx  eax, paddleX
    cmp    eax, 1
    jle    ReadInputDone
    dec    paddleX
    jmp    ReadInputDone

DoMoveRight:
    ; step 1
    movzx  eax, paddleX
    add    eax, PADDLE_LEN
    cmp    eax, SCREEN_W - 2
    jge    ReadInputDone
    inc    paddleX
    ; step 2
    movzx  eax, paddleX
    add    eax, PADDLE_LEN
    cmp    eax, SCREEN_W - 2
    jge    ReadInputDone
    inc    paddleX
    ; step 3  ← increased speed
    movzx  eax, paddleX
    add    eax, PADDLE_LEN
    cmp    eax, SCREEN_W - 2
    jge    ReadInputDone
    inc    paddleX
    jmp    ReadInputDone

DoQuit:
    mov    gameOver, 1

ReadInputDone:
    ret
ReadInput ENDP

; ============================================================
;  UpdateBall - movement + wall/paddle/brick collision
; ============================================================
UpdateBall PROC
    ; --- horizontal movement ---
    movsx  eax, ballDX
    movzx  ecx, ballX
    add    ecx, eax

    cmp    ecx, 0             ; hit left wall?
    jge    CheckRightWall
    neg    ballDX
    mov    ecx, 0

CheckRightWall:
    cmp    ecx, SCREEN_W - 1  ; hit right wall?
    jl     SetNewBallX
    neg    ballDX
    mov    ecx, SCREEN_W - 2

SetNewBallX:
    mov    ballX, cl

    ; --- vertical movement ---
    movsx  eax, ballDY
    movzx  ecx, ballY
    add    ecx, eax

    cmp    ecx, 1             ; hit top wall?
    jge    CheckBallFloor
    neg    ballDY
    mov    ecx, 1

CheckBallFloor:
    cmp    ecx, PADDLE_ROW + 1  ; fell past paddle?
    jl     CheckBallPaddle

    ; lose a life
    dec    lives
    cmp    lives, 0
    jle    SetBallGameOver

    ; reset ball to centre
    mov    ballX,    40
    mov    ballY,    15
    mov    oldBallX, 40
    mov    oldBallY, 15
    mov    ballDX,   1
    mov    ballDY,   -1
    ret

SetBallGameOver:
    mov    gameOver, 1
    ret

CheckBallPaddle:
    cmp    cl, PADDLE_ROW     ; is ball on paddle row?
    jne    SetNewBallY

    movzx  eax, paddleX
    movzx  edx, ballX
    cmp    edx, eax           ; ball left of paddle?
    jl     SetNewBallY
    add    eax, PADDLE_LEN
    cmp    edx, eax           ; ball right of paddle?
    jge    SetNewBallY

    neg    ballDY             ; bounce upward

    ; angle: left half = go left, right half = go right
    movzx  eax, paddleX
    add    eax, PADDLE_LEN / 2
    movzx  edx, ballX
    cmp    edx, eax
    jge    PaddleAngleRight
    mov    ballDX, -1
    jmp    SetNewBallY
PaddleAngleRight:
    mov    ballDX, 1

SetNewBallY:
    mov    ballY, cl
    call   CheckBrickCollision
    ret
UpdateBall ENDP

; ============================================================
;  CheckBrickCollision
;
;  Brick bounding box:
;    left  = BRICK_START_X + col * BRICK_W
;    right = left + 4       (5 chars wide: [===])
;    top   = BRICK_START_Y + row * BRICK_H
;    bot   = top + (BRICK_H - 1)
; ============================================================
CheckBrickCollision PROC
    mov    esi, 0              ; row

ScanRowLoop:
    cmp    esi, BRICK_ROWS
    jge    ScanAllDone

    mov    edi, 0              ; col

ScanColLoop:
    cmp    edi, BRICK_COLS
    jge    ScanNextRow

    ; skip dead bricks
    mov    eax, esi
    mov    ecx, BRICK_COLS
    mul    ecx
    add    eax, edi
    mov    bl, bricks[eax]
    cmp    bl, 0
    je     ScanNextCol

    ; brick left edge
    mov    eax, edi
    mov    ecx, BRICK_W
    mul    ecx
    add    eax, BRICK_START_X
    mov    brickScrX, eax

    ; brick top edge
    mov    eax, esi
    mov    ecx, BRICK_H
    mul    ecx
    add    eax, BRICK_START_Y
    mov    brickScrY, eax

    ; vertical overlap check
    movzx  eax, ballY
    cmp    eax, brickScrY
    jl     ScanNextCol
    mov    ebx, brickScrY
    add    ebx, BRICK_H - 1
    cmp    eax, ebx
    jg     ScanNextCol

    ; horizontal overlap check
    movzx  eax, ballX
    cmp    eax, brickScrX
    jl     ScanNextCol
    mov    ebx, brickScrX
    add    ebx, 4
    cmp    eax, ebx
    jg     ScanNextCol

    ; --- HIT ---
    mov    eax, esi
    mov    ecx, BRICK_COLS
    mul    ecx
    add    eax, edi
    mov    bricks[eax], 0    ; destroy brick

    neg    ballDY             ; bounce
    add    score, 10          ; +10 points

    dec    totalBricks
    cmp    totalBricks, 0
    jne    RefreshAfterHit
    mov    gameOver, 2        ; all gone = YOU WIN
    jmp    ScanAllDone

RefreshAfterHit:
    call   DrawAllBricks      ; redraw brick grid
    jmp    ScanAllDone

ScanNextCol:
    inc    edi
    jmp    ScanColLoop

ScanNextRow:
    inc    esi
    jmp    ScanRowLoop

ScanAllDone:
    ret
CheckBrickCollision ENDP

; ============================================================
;  DrawEndScreen
; ============================================================
DrawEndScreen PROC
    mov    dh, 12
    mov    dl, 10
    call   Gotoxy

    cmp    gameOver, 2
    je     PrintWinMsg

    mov    eax, 0Ch           ; bright red
    call   SetTextColor
    mov    edx, OFFSET gameOverMsg
    call   WriteString
    ret

PrintWinMsg:
    mov    eax, 0Ah           ; bright green
    call   SetTextColor
    mov    edx, OFFSET winMsg
    call   WriteString
    ret
DrawEndScreen ENDP

END main