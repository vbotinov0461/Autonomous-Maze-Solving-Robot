;*******************************************************************
;* Final Project                                                   *
;*******************************************************************

; export symbols
            XDEF Entry, _Startup            ; export 'Entry' symbol
            ABSENTRY Entry        ; for absolute assembly: mark this as application entry point

; Include derivative-specific definitions 
		INCLUDE 'derivative.inc' 
		
; equates section
;*******************************************************************
;CLEAR_HOME  EQU     $01         ; Clear the display and home the cursor
;INTERFACE   EQU     $38         ; 8 bit interface, two line display
;CURSOR_OFF  EQU     $0C         ; Display on, cursor off
;SHIFT_OFF   EQU     $06         ; Address increments, no character shift
;LCD_SEC_LINE EQU    64          ; Starting addr. of 2nd line of LCD (note decimal value!)

;NULL        EQU     00          ; The string ’null terminator’
;CR          EQU     $0D         ; ’Carriage Return’ character
;SPACE       EQU     ' '         ; The ’space’ character
                   
LCD_DAT     EQU     PORTB       ; LCD data port, bits - PB7,...,PB0
LCD_CNTR    EQU     PTJ         ; LCD control port, bits - PJ7(E),PJ6(RS)
LCD_E       EQU     $80         ; LCD E-signal pin
LCD_RS      EQU     $40         ; LCD RS-signal pin

REV_INT     EQU     23;***       1 second delay (at 23Hz) (ADJUSTIBLE)
FWD_TRN_INT EQU     11;***       0.5 second delay (at 23Hz) (ADJUSTIBLE)
DRIFT_INT   EQU     11;***       0.5 second delay (at 23Hz) (ADJUSTIBLE)
FWD_INT     EQU     23;***       1 second delay (at 23Hz) (ADJUSTIBLE)
TURN_INT    EQU     11;***       0.5 second delay (at 23Hz) (ADJUSTIBLE)
B_TRN_INT   EQU     11;***       0.5 second delay (at 23Hz) (ADJUSTIBLE)

START       EQU     0            ;States
FWD         EQU     1
FWD_TRN     EQU     2
TURN        EQU     3
REVERSE     EQU     4
ALL_STP     EQU     5
BLOCK_TRN   EQU     6
INTER       EQU     7
DRIFT       EQU     8

SENS_BLACK  EQU     20;***       Voltage level of senser when over black tape (Adjustible)
SENS_DRIF_L EQU     27;***       Voltage level of senser E_F voltage divider drift left (Adjustible)
SENS_DRIF_R EQU     23;***       Voltage level of senser E_F voltage divider drift right (Adjustible)

STACK_SIZE  EQU     32           ; Define the stack size
NORTH       EQU     0
EAST        EQU     1
SOUTH       EQU     2
WEST        EQU     3



; variable section
;*******************************************************************
            ORG     $3800   ; Where our TOF counter register lives    

TOF_COUNTER dc.b    0       ; The timer, incremented at 23Hz
CRNT_STATE  dc.b    5       ; Current state register
T_REV       ds.b    1       ; REV time
T_FWD_TRN   ds.b    1       ; FWD_TURN time
T_DRIFT     ds.b    1       ; Drift time
T_FWD       ds.b    1       ; Forwrd time after correction
T_TURN      ds.b    1       ; Turn time to disalighn with current black tape
T_B_TRN     ds.b    1       ; Turn time to disalighn with current black tape

SENSOR_LINE dc.b    $01     ; Storage for guider sensor readings
SENSOR_BOW  dc.b    $23
SENSOR_PORT dc.b    $45
SENSOR_MID  dc.b    $67
SENSOR_STBD dc.b    $89
SENSOR_NUM  ds.b    1       ; The currently selected sensor

BLOCK_IND   dc.b    0       ; Bolean indicators
LEFT_IND    dc.b    0
RIGHT_IND   dc.b    0

STACK_BASE  ds.b    STACK_SIZE ; Reserve stack space
STACK_PTR   ds.b    2       ; Reserve 2 bytes for stack pointer
DIR         ds.b    1       ; Current Direction of bot

;TOP_LINE    ds.b    20      ; Top line of display
;            FCB     NULL    ; terminated by null
            
;BOT_LINE    ds.b    20      ; Bottom line of display
;            FCB     NULL    ; terminated by null

;CLEAR_LINE  FCC     ' '
;            FCB     NULL    ; terminated by null

TEMP        ds.b    1       ; Temporary location

; code section
;*******************************************************************
            ORG     $4000           ; Program start location
Entry:                              ; Entry point
_Startup:                           ; Startup routine

            CLI                     ; Enable interrupts
            LDS     #$4000          ; Initialize SP

            JSR     INIT            
            JSR     openADC         ; Initialize the ADC for line tracking
            JSR     initLCD         ; Initialize the LCD
            jsr     clrLCD 
            
            LDX     #msg1   ; Display msg1                             
            JSR     putsLCD ; 
                    
            JSR     INIT_STACK
            LDAA    #NORTH
            STAA    DIR
            JSR     PUSH_STACK    

            JSR     ENABLE_TOF      ; Jump to TOF initialization

   
MAIN:       LDAA    CRNT_STATE      ; Load current state
            ;JSR     UPDT_DISPL
            JSR     DISPATCHER      ; Call dispatcher
            BRA     MAIN            ; Loop to MAIN

; data section
;*******************************************************************
msg1        dc.b    "State ", 0
tab:        dc.b    "STAR     ", 0
            dc.b    "FORWARD     ", 0
            dc.b    "FWD_T    ", 0
            dc.b    "TUR      ", 0
            dc.b    "RV       ", 0
            dc.b    "AL_STP   ", 0
            dc.b    "B_TRN    ", 0
            dc.b    "INTERSEC ", 0
            dc.b    "DRIFT   ", 0
           

; subroutine section
;*******************************************************************
DISPATCHER: CMPA    #START              ; If it’s the START state
            BNE     NOT_START           ; Branch if not START
            JSR     START_ST            ; Call START_ST routine
            BRA     DISP_EXIT           ; Exit dispatcher

NOT_START:  CMPA    #FWD                ; Check for FWD state
            BNE     NOT_FWD             ; Branch if not FWD
            JSR     FWD_ST              ; Call FWD_ST routine
            BRA     DISP_EXIT           ; Exit dispatcher

NOT_FWD:    CMPA    #FWD_TRN            ; Check for Forward turn state
            BNE     NOT_FWD_TRN         ; Branch if not fwr_trn
            JSR     FWD_TRN_ST          ; Call FWD_TRN_ST routine
            BRA     DISP_EXIT           ; Exit dispatcher

NOT_FWD_TRN:CMPA    #TURN               ; Check for TURN state
            BNE     NOT_TURN            ; Branch if not TURN
            JSR     TURN_ST             ; Call TURN_ST routine
            BRA     DISP_EXIT           ; Exit dispatcher               
            
NOT_TURN:   CMPA    #REVERSE            ; Check for REVERSE state
            BNE     NOT_REVERSE         ; Branch if not REVERSE
            JSR     REV_ST              ; Call REV_ST routine
            BRA     DISP_EXIT           ; Exit dispatcher            

NOT_REVERSE:CMPA    #ALL_STP            ; Check for ALL_STP state
            BNE     NOT_ALL_STP         ; Branch if not ALL_STP
            JSR     ALL_STP_ST          ; Call ALL_STP_ST routine
            BRA     DISP_EXIT           ; Exit dispatcher

NOT_ALL_STP:CMPA    #BLOCK_TRN          ; Check for B_TRN state
            BNE     NOT_B_TRN           ; Branch if not B_TRN 
            JSR     B_TRN_ST            ; Call B_TRN_ST routine
            BRA     DISP_EXIT           ; Exit dispatcher

NOT_B_TRN:  CMPA    #INTER              ; Check for INTER state
            BNE     NOT_INTER           ; Branch if not INTER
            JSR     INTER_ST            ; Call INTER_ST routine
            BRA     DISP_EXIT           ; Exit dispatcher

NOT_INTER:  CMPA    #DRIFT              ; Check for DRIFT state
            BNE     NO_DRIFT            ; Branch if not DRIFT
            JSR     DRIFT_ST            ; Call DRIFT_ST routine
            BRA     DISP_EXIT           ; Exit dispatcher            
            
                        
NO_DRIFT:  SWI                         ; Stop if undefined state
DISP_EXIT:  RTS                         ; Exit from the state dispatcher

;State actions
;*******************************************************************
START_ST:   BRCLR   PORTAD0, $04, NO_FWD       ; Start state code here
            
            JSR     INIT_FWD                   ; Initialize the FORWARD state
            MOVB    #FWD, CRNT_STATE           ; Go into the FORWARD state
            BRA     START_EXIT
NO_FWD:     NOP                                ; Else
START_EXIT: RTS                                ; Return to MAIN


;Forward
;------------------------------------------------------------------------------------------------------------------------------
FWD_ST:     BRSET   PORTAD0, $08, NOT_ALSTOP    ; Checks back bumper and if trigered moves to all stop state
            JSR     INIT_ALL_STP
            MOVB    #ALL_STP, CRNT_STATE
            BRA     FWD_EXIT

NOT_ALSTOP: BRSET   PORTAD0, $04, NOT_REV       ; If FWD_BUMP
            MOVB    #REVERSE, CRNT_STATE        ; Set state to REVERSE
            BRA     FWD_EXIT                    ; Exit to MAIN

NOT_REV:    JSR     G_LEDS_ON                   ; Enable the guider LEDs
            JSR     READ_SENS                   ; Read the 5 guider sensors
            JSR     G_LEDS_OFF                  ; Disable the guider LEDs
            ;JSR     DISPLAY_SEN                ; Display sens vals 
            
            LDAA    SENSOR_PORT                 ; Load port sens val into ACCA
            CMPA    #SENS_BLACK                 ; Compare sens val to over black line val
            BCC     NOT_PORT                    ; If not over black line/sens val is less then SENS_BLACK branch to not_port
            LDAA    #1
            STAA    LEFT_IND                    ; Indicate a left turn
            BRA     YES_PORT                    ; and end sub ruteen

NOT_PORT:   LDAA    SENSOR_STBD                 ; Load star board sens val into ACCA
            CMPA    #SENS_BLACK                 ; Compare sens val to over black line val
            BCC     NOT_STAR                    ; If not over black line/sens val is less then SENS_BLACK branch to not_star
            
YES_PORT:   LDAA    SENSOR_STBD                 ; Checks if Port and STAR board
            CMPA    #SENS_BLACK                 ; 
            BCC     POR_NO_STAR                 ; 
            
            LDAA    #1
            STAA    RIGHT_IND                   ; Indicate a right turn
POR_NO_STAR:JSR     INIT_INTER
            MOVB    #INTER, CRNT_STATE          ; If over black line change state to intersection
            BRA     FWD_EXIT                    ; and end sub ruteen

NOT_STAR:   LDAA    TOF_COUNTER                 ; If Tc > TFWD then - Make sure the robot moves forward a litte before correcting drift
            CMPA    T_FWD                       ; Compare with FWD time
            BCC     NOT_DRIFT                   ; Branch if not time
            
            LDAA    SENSOR_LINE                 ; Load E-F sens / voltage div into ACCA
            CMPA    #SENS_DRIF_L                 ; Compare to val if the sensers are difting left off the tape
            BCC     NOT_DRIFT_L                 ; If no drift/sens val is less then SENS_DRIF_L branch to not_Drift_L
            JSR     INIT_LEFT
            MOVB    #DRIFT, CRNT_STATE          ; If drift left then change state to DRIFT_L
            BRA     FWD_EXIT                    ; and end sub ruteen

NOT_DRIFT_L:LDAA    SENSOR_LINE                  
            CMPA    #SENS_DRIF_R
            BHI     NOT_DRIFT                   ; Same thing just the if sens val is larger then #SENS_DRIF_R branch
            JSR     INIT_RIGHT
            MOVB    #DRIFT, CRNT_STATE
            BRA     FWD_EXIT    

NOT_DRIFT:  NOP  
FWD_EXIT:   RTS                                 ; Return to MAIN
;------------------------------------------------------------------------------------------------------------------------------

;Gos forward a little alighn pivit point before turning
;------------------------------------------------------------------------------------------------------------------------------
FWD_TRN_ST: LDAA    TOF_COUNTER                 ; If Tc > TFWD_TURN then
            CMPA    T_FWD_TRN                   ; Compare with FWD_TURN time
            BNE     FWD_TRN_EXIT                ; Branch if not time
            
            LDAA    LEFT_IND
            CMPA    #1                          ; Check if left
            BNE     NOT_L_TRN
            
            JSR     INIT_LEFT                   ; Initialize LEFT turn
            LDAA    #0                                                                                
            STAA    LEFT_IND
            STAA    RIGHT_IND
            BRA     YES_L                    
            
NOT_L_TRN:  JSR     INIT_RIGHT                  ; Otherwise initialize RIGHT turn
            LDAA    #0
            STAA    RIGHT_IND

YES_L:      MOVB    #TURN, CRNT_STATE           ; Set state to TURN
            BRA     FWD_TRN_EXIT                ; Exit to MAIN
                                
FWD_TRN_EXIT:RTS
;------------------------------------------------------------------------------------------------------------------------------

;Turn
;------------------------------------------------------------------------------------------------------------------------------
TURN_ST:    LDAA    TOF_COUNTER                 ; If Tc > Tturn then
            CMPA    T_TURN                      ; Compare with TURN time
            BCC     TURN_EXIT                   ; Branch if less then time
            
            JSR     G_LEDS_ON                   ; Enable the guider LEDs
            JSR     READ_SENS                   ; Read the 5 guider sensors
            JSR     G_LEDS_OFF                  ; Disable the guider LEDs
            ;JSR     DISPLAY_SEN                 ; Display sens vals    
            
            LDAA    SENSOR_BOW                  ; Continues making turn 90 degrees until both Bow and Mid sens are over black tape
            CMPA    #SENS_BLACK                 ; When the voltage of both sensers are greater then sens_black tape voltage
            BCC     NOT_SENS
            
            LDAA    SENSOR_MID
            CMPA    #SENS_BLACK
            BCC     NOT_SENS
            
            JSR     INIT_FWD
            MOVB    #FWD, CRNT_STATE
            BRA     TURN_EXIT

NOT_SENS:   NOP
TURN_EXIT:  RTS
;------------------------------------------------------------------------------------------------------------------------------

;Reverse
;------------------------------------------------------------------------------------------------------------------------------
REV_ST:     LDAA    TOF_COUNTER                 ; If Tc > Trev then
            CMPA    T_REV                       ; Compare with REV time
            BNE     NO_REV_TRN                  ; Branch if not time
            JSR     INIT_B_TRN                  ; Initialize REV_TRN state
            MOVB    #BLOCK_TRN, CRNT_STATE      ; Set state to BLOCK_TRN
            BRA     REV_EXIT                    ; Exit to MAIN
NO_REV_TRN: NOP                                 ; Else
REV_EXIT:   RTS                                 ; Return to MAIN
;------------------------------------------------------------------------------------------------------------------------------

;All Stop
;------------------------------------------------------------------------------------------------------------------------------
ALL_STP_ST: BRSET   PORTAD0, $04, NO_START      ; If FWD_BUMP
            BCLR    PTT, %00110000              ; Initialize START state (turns motors off)
            MOVB    #START, CRNT_STATE          ; Set state to START
            BRA     ALL_STP_EXIT                ; Exit to MAIN
NO_START:   NOP                                 ; Else
ALL_STP_EXIT:RTS                                ; Return to MAIN

;------------------------------------------------------------------------------------------------------------------------------

;Blocked turn
;------------------------------------------------------------------------------------------------------------------------------
B_TRN_ST:   LDAA    TOF_COUNTER                 ; If Tc > Tb-trn then
            CMPA    T_B_TRN                     ; Compare with B_TRN time
            BCC     B_TRN_EXIT                  ; Branch if less then time
            
            JSR     G_LEDS_ON                   ; Enable the guider LEDs
            JSR     READ_SENS                   ; Read the 5 guider sensors
            JSR     G_LEDS_OFF                  ; Disable the guider LEDs
            ;JSR     DISPLAY_SEN                 ; Display sens vals    
            
            LDAA    SENSOR_BOW                  ; Continues making turn 180 degrees until both Bow and Mid sens are over black tape
            CMPA    #SENS_BLACK                 ; When the voltage of both sensers a greater then sens_black tape voltage
            BCC     NO_SENS                     
            
            LDAA    SENSOR_MID
            CMPA    #SENS_BLACK
            BCC     NO_SENS
            
            JSR     INIT_FWD
            LDAA    #1
            STAA    BLOCK_IND                   ; Indicate that the bot hit a wall and has turned around
            JSR     FLIP_DIR
            MOVB    #FWD, CRNT_STATE
            BRA     B_TRN_EXIT

NO_SENS:   NOP
B_TRN_EXIT: RTS
;------------------------------------------------------------------------------------------------------------------------------

;Intersection
;------------------------------------------------------------------------------------------------------------------------------ 
INTER_ST:   LDAA    #1                          ; Check if the bot hit a wall before coming to this intersection
            CMPA    BLOCK_IND
            BNE     NOT_BLOCK            
            
            JSR     POP_STACK                   ; Delete wrong dir
            LDAA    #0                          ; Clear block indicator
            STAA    BLOCK_IND
            LDAA    LEFT_IND                    ; Check for left indicator
            CMPA    #1
            BNE     NO_LEFT                     ; If no left indicator branch to no-left
            
                                                ; Checking left is the dir that the bot came from
            LDAA    DIR                         ; push dir into general stack
            PSHA
            JSR     CHECK_STACK                 ; Flip dir before intersection and load into TEMP
            STAA    DIR
            JSR     FLIP_DIR
            LDAA    DIR
            STAA    TEMP
            PULA                                ; and pull current dir off general stack
            STAA    DIR
            PSHA                        
            JSR     UPD_DIR_L                   ; Update dir stack if the bot were to take left
            JSR     CHECK_STACK                 ; Load updated dir stack into ACCA
            CMPA    TEMP                        ; Compare fliped past dir to dir if left turn
            BNE     YES_LEFT                    ; Continue with left if not equel
            
            JSR     POP_STACK                   ; If equal clear dir stack
            PULA                                ; and pull current dir off general stack
            STAA    DIR 
            BRA     NOT_LEFT
            
NO_LEFT:    LDAA    DIR                         ; Same as above exept for right turn
            PSHA
            JSR     CHECK_STACK
            STAA    DIR
            JSR     FLIP_DIR
            LDAA    DIR
            STAA    TEMP
            PULA                                ; and pull current dir off general stack
            STAA    DIR
            PSHA
            JSR     UPD_DIR_R
            JSR     CHECK_STACK
            CMPA    TEMP
            BNE     YES_RIGHT
            
            JSR     POP_STACK
            PULA
            STAA    DIR
            BRA     NOT_RIGHT                   ; If not left or right then straight


NOT_BLOCK:  LDAA    #1                          ; If left path turn left
            CMPA    LEFT_IND
            BNE     NOT_LEFT
            JSR     UPD_DIR_L                   ; Update stack with new direction
YES_LEFT:   JSR     INIT_FWD_TRN
            LDAA    #0                          ; Clear indicator
            STAA    RIGHT_IND
            MOVB    #FWD_TRN, CRNT_STATE
            BRA     INTER_EXIT
            
            
NOT_LEFT:   LDAA    #1                          ; If left path turn left
            CMPA    RIGHT_IND
            BNE     NOT_RIGHT                   ; If not Left then right
            JSR     UPD_DIR_R                   ; Update stack with new direction
YES_RIGHT:  JSR     INIT_FWD_TRN
            MOVB    #FWD_TRN, CRNT_STATE
            BRA     INTER_EXIT

NOT_RIGHT:  JSR     INIT_FWD
            JSR     PUSH_STACK
            MOVB    #FWD, CRNT_STATE

INTER_EXIT: RTS
;------------------------------------------------------------------------------------------------------------------------------ 

;Drift state
;------------------------------------------------------------------------------------------------------------------------------         
DRIFT_ST:   LDAA    TOF_COUNTER                 ; If Tc > Tdrift then
            CMPA    T_DRIFT                     ; Compare with drift time
            BNE     N_DRIFT                     ; Branch if not time
            JSR     INIT_FWD                    ; Initialize FWD state
            MOVB    #FWD, CRNT_STATE            ; Set state to FWD
            BRA     DRIFT_EXIT                  ; Exit to MAIN

N_DRIFT:    NOP                                 ; Else
DRIFT_EXIT: RTS
;------------------------------------------------------------------------------------------------------------------------------    

;Motor controles
;//////////////////////////////////////////////////////////////////////////////////////
;*******************************************************************
INIT_FWD:   BCLR    PORTA,%00000011        ; Set FWD direction for both motors
            BSET    PTT,%00110000          ; Turn on the drive motors
            LDAA    TOF_COUNTER            ; Mark the fwd time Tfwd
            ADDA    #FWD_INT
            STAA    T_FWD
            RTS

;*******************************************************************
INIT_FWD_TRN:BCLR   PORTA,%00000011        ; Set FWD direction for both motors
            BSET    PTT,%00110000          ; Turn on the drive motors
            LDAA    TOF_COUNTER            ; Mark the fwd turn time Tfwd
            ADDA    #FWD_TRN_INT
            STAA    T_FWD_TRN
            RTS

;*******************************************************************
INIT_LEFT:  BSET    PORTA,%00000001        ; Reverse Port motor
            BSET    PTT,%00110000          ; Turn on the drive motors
            LDAA    TOF_COUNTER            ; Mark the drift time T_dift
            ADDA    #DRIFT_INT
            STAA    T_DRIFT
            
            LDAA    TOF_COUNTER            ; Mark the drift time T_TURN
            ADDA    #TURN_INT
            STAA    T_TURN
            RTS

;*******************************************************************
INIT_RIGHT: BSET    PORTA,%00000010        ; Reverse STAR board motor
            BSET    PTT,%00110000          ; Turn on the drive motors
            LDAA    TOF_COUNTER            ; Mark the drift time T_dift
            ADDA    #DRIFT_INT
            STAA    T_DRIFT
            
            LDAA    TOF_COUNTER            ; Mark the drift time T_TURN
            ADDA    #TURN_INT
            STAA    T_TURN
            RTS             
                        
;*******************************************************************
INIT_REV:   BSET    PORTA,%00000011        ; Set REV direction for both motors
            BSET    PTT,%00110000          ; Turn on the drive motors
            LDAA    TOF_COUNTER            ; Mark the fwd time Tfwd
            ADDA    #REV_INT
            STAA    T_REV
            RTS
            
;*******************************************************************
INIT_ALL_STP:BCLR  PTT,%00110000        ; Turn off the drive motors
            RTS
            
;*******************************************************************
INIT_B_TRN: BSET    PORTA,%00000010        ; Set REV dir. for STARBOARD (right) motor
            BSET    PTT,%00110000          ; Turn on the drive motors
            LDAA    TOF_COUNTER            ; Mark the Block turn time Tb_trn
            ADDA    #B_TRN_INT
            STAA    T_B_TRN
            RTS
            
;******************************************************************************************
INIT_INTER: BCLR  PTT,%00110000        ; Turn off the drive motors
            RTS
            
;//////////////////////////////////////////////////////////////////////////////////////////



; utility subroutines
;//////////////////////////////////////////////////////////////////////////////////////////

;Display
;//////////////////////////////////////////////////////////////////////////////////////////

;******************************************************************************************
            ;BSET DDRB,%11111111 ; configure pins PS7,PS6,PS5,PS4 for output
            ;BSET DDRJ,%11000000 ; configure pins PE7,PE4 for output
initLCD:    LDY #2000 ; wait for LCD to be ready
            JSR del_50us ; -"-
            LDAA #$28 ; set 4-bit data, 2-line display
            JSR cmd2LCD ; -"-
            LDAA #$0C ; display on, cursor off, blinking off
            JSR cmd2LCD ; -"-
            LDAA #$06 ; move cursor right after entering a character
            JSR cmd2LCD ; -"-
            RTS
            
;*******************************************************************
clrLCD:     LDAA #$01 ; clear cursor and return to home position
            JSR cmd2LCD ; -"-
            LDY #40 ; wait until "clear cursor" command is complete
            JSR del_50us ; -"-
            RTS
;*******************************************************************
;* ([Y] x 50us)-delay subroutine. E-clk=41,67ns.                   *
;*******************************************************************
;41.75ns/e-clock, 50us total. 50us/41.75ns =1197.3 = 1197
 
del_50us:   PSHX          ;2 E-clk
;in the next instruction, it can be seen that the loop is repeated 30 times.
;1197/3=39.9 = 40
;thus the following segment should take 40 eclocks

eloop:      LDX #30       ;2 E-clk -
iloop:      PSHA          ;2 E-clk | 7 e-clks
            PULA          ;3 E-clk -
                          ;        |
            PSHA          ;2 E-clk | 
            PULA          ;3 E-clk |
            PSHA          ;2 E-clk | 
            PULA          ;3 E-clk |
            PSHA          ;2 E-clk | 
            PULA          ;3 E-clk | 30 e-clks
            PSHA          ;2 E-clk | 
            PULA          ;3 E-clk |
            PSHA          ;2 E-clk | 
            PULA          ;3 E-clk |
            PSHA          ;2 E-clk | 
            PULA          ;3 E-clk |
                          ;        |
            DBNE X,iloop  ;3 E-clk - 3 e-clks
            
            DBNE Y,eloop  ;3 E-clk
            PULX          ;3 E-clk
            RTS           ;5 E-clk
            
;*******************************************************************
cmd2LCD:    BCLR LCD_CNTR,LCD_RS ; select the LCD Instruction Register (IR)
            JSR dataMov ; send data to IR
            RTS

;*******************************************************************
putsLCD:  LDAA  1,X+ ; get one character from the string
          BEQ   donePS ; reach NULL character?
          JSR   putcLCD
          BRA   putsLCD
donePS:   RTS

;*******************************************************************
putcLCD:    BSET LCD_CNTR,LCD_RS ; select the LCD Data register (DR)
            JSR dataMov ; send data to DR
            RTS
            
;*******************************************************************            
dataMov:  BSET  LCD_CNTR,LCD_E ; pull the LCD E-sigal high
          STAA  LCD_DAT ; send the upper 4 bits of data to LCD
          BCLR  LCD_CNTR,LCD_E ; pull the LCD E-signal low to complete the write oper.
          LSLA  ; match the lower 4 bits with the LCD data pins by shifting
          LSLA  ; -"-
          LSLA  ; -"-
          LSLA  ; -"-
          BSET  LCD_CNTR,LCD_E ; pull the LCD E signal high
          STAA  LCD_DAT ; send the lower 4 bits of data to LCD
          BCLR  LCD_CNTR,LCD_E ; pull the LCD E-signal low to complete the write oper.
          LDY   #1 ; adding this delay will complete the internal
          JSR   del_50us ; operation for most instructions
          RTS

;*******************************************************************
UPDT_DISPL: LDAA  #$86            ; Move LCD cursor to the 1st row, end of msg2
            JSR   cmd2LCD         ;
            LDAB  CRNT_STATE      ; Display current state
            LSLB                  ; "
            LSLB                  ; "
            LSLB                  ; "
            LDX   #tab            ; "
            ABX                   ; "
            JSR   putsLCD         ; "
            RTS

;//////////////////////////////////////////////////////////////////////////////////////////       
                            
;Robot line following 
;////////////////////////////////////////////////////////////////////////////////////////// 
; Initialize the ADC for line following
;******************************************************************************************
openADC:    MOVB    #$80,ATDCTL2         ; Turn on ADC (ATDCTL2 @ $0082)
            LDY     #1                   ; Wait for 50 us for ADC to be ready
            JSR     del_50us             ; - " -
            MOVB    #$20,ATDCTL3         ; 4 conversions on channel AN1 (ATDCTL3 @ $0083)
            MOVB    #$97,ATDCTL4         ; 8-bit resolution, prescaler=48 (ATDCTL4 @ $0084)
            RTS           

;****************************************************************************************** 
G_LEDS_ON   BSET    PORTA,%00100000      ; Set bit 5
            RTS  

;****************************************************************************************** 
G_LEDS_OFF  BCLR    PORTA,%00100000     ; clear bit 5
            RTS
            
;****************************************************************************************** 
READ_SENS:  CLR     SENSOR_NUM          ; Select sensor number 0
            LDX     #SENSOR_LINE        ; Point at the start of the sensor array
             
RS_MAIN_L:  LDAA    SENSOR_NUM          ; Select the correct sensor input
            JSR     SELECT_SENS         ; on the hardware
            LDY     #400                ; 20 ms delay to allow the
            JSR     del_50us            ; sensor to stabilize
            
            LDAA    #%10000001          ; Start A/D conversion on AN1
            STAA    ATDCTL5
            BRCLR   ATDSTAT0,$80,*      ; Repeat until A/D signals done
            
            LDAA    ATDDR0L             ; A/D conversion is complete in ATDDR0L
            STAA    0,X                 ; so copy it to the sensor register
            CPX     #SENSOR_STBD        ; If this is the last reading
            BEQ     RS_EXIT             ; Then exit
            
            INC     SENSOR_NUM          ; Else, incre ment the sensor number
            INX                         ; and the pointer into the sensor array
            BRA     RS_MAIN_L           ; and do it again
RS_EXIT:    RTS

;****************************************************************************************** 
SELECT_SENS:PSHA                        ; Save the sensor number for the moment
            
            LDAA    PORTA               ; Clear the sensor selection bits to zeros
            ANDA    #%11100011          ; and save it into TEMP
            STAA    TEMP                
            
            PULA                        ; Get the sensor number
            ASLA                        ; Shift the selection number left, twice
            ASLA                        ;
            ANDA    #%00011100          ; Clear irrelevant bit positions
            
            ORAA    TEMP                ; OR it into the sensor bit positions
            STAA    PORTA               ; Update the hardware
            RTS 
            
;****************************************************************************************** 
INIT:       BCLR    DDRAD,$FF       ; Make PORTAD an input (DDRAD @ $0272)
            BSET    DDRA,$FF        ; Make PORTA an output (DDRA @ $0002)
            BSET    DDRT,%00110000  ; STAR_SPEED, PORT_SPEED
            BSET    DDRB,%11111111 ; configure pins PS7,PS6,PS5,PS4 for output
            BSET    DDRJ,%11000000 ; configure pins PE7,PE4 for output
            RTS
                       
;//////////////////////////////////////////////////////////////////////////////////////////
                                                      
            
 ;Timer stuff
 ;//////////////////////////////////////////////////////////////////////////////////////////            
;************************************************************
ENABLE_TOF: LDAA    #%10000000
            STAA    TSCR1                ; Enable TCNT
            STAA    TFLG2                ; Clear TOF
            LDAA    #%10000100           ; Enable TOI and select prescale factor equal to 16
            STAA    TSCR2
            RTS
             
;************************************************************
TOF_ISR:    INC     TOF_COUNTER
            LDAA    #%10000000           ; Clear
            STAA    TFLG2                ; TOF
            RTI
;//////////////////////////////////////////////////////////////////////////////////////////


;Stack for keeping directions
;////////////////////////////////////////////////////////////
;************************************************************
INIT_STACK: LDX     #STACK_BASE + STACK_SIZE ; Set stack pointer to the end of stack space
            STX     STACK_PTR
            RTS
            
;************************************************************
PUSH_STACK: LDAA    DIR                  ; Load DIR to push into ACCA
            LDX     STACK_PTR
            STAA    -1,X                 ; Store data at the top of the stack, decrementing X
            STX     STACK_PTR            ; Update the stack pointer
            RTS
            
;************************************************************
POP_STACK:  LDX     STACK_PTR
            LDAA    0,X                  ; Load data from the stack
            INX                          ; Increment stack pointer to "remove" data
            STX     STACK_PTR            ; Update the stack pointer
            RTS
            
;************************************************************
CHECK_STACK:LDX     STACK_PTR
            LDAA    0,X                  ; Load data from the stack
            RTS
                        
;************************************************************
UPD_DIR_L:  LDAA    DIR
            CMPA    #NORTH
            BNE     NOT_NORTH
            LDAA    #WEST
            STAA    DIR
            JSR     PUSH_STACK
            RTS
            
NOT_NORTH:  CMPA    #EAST
            BNE     NOT_WEST
            LDAA    #NORTH
            STAA    DIR
            JSR     PUSH_STACK
            RTS

NOT_WEST:   CMPA    #SOUTH
            BNE     NOT_SOUTH
            LDAA    #EAST
            STAA    DIR
            JSR     PUSH_STACK
            RTS

NOT_SOUTH:  LDAA    #SOUTH
            STAA    DIR
            JSR     PUSH_STACK
            RTS

;************************************************************
UPD_DIR_R:  LDAA    DIR
            CMPA    #NORTH
            BNE     NO_NORTH
            LDAA    #EAST
            STAA    DIR
            JSR     PUSH_STACK
            RTS
            
NO_NORTH:   CMPA     #EAST
            BNE     NO_WEST
            LDAA    #SOUTH
            STAA    DIR
            JSR     PUSH_STACK
            RTS

NO_WEST:    CMPA    #SOUTH
            BNE     NO_SOUTH
            LDAA    #WEST
            STAA    DIR
            JSR     PUSH_STACK
            RTS

NO_SOUTH:   LDAA    #NORTH
            STAA    DIR
            JSR     PUSH_STACK
            RTS
            
;************************************************************
FLIP_DIR:   LDAA    DIR
            CMPA    #NORTH
            BNE     N_NORTH
            LDAA    #SOUTH
            STAA    DIR
            RTS
            
N_NORTH:    CMPA    #EAST
            BNE     N_WEST
            LDAA    #WEST
            STAA    DIR
            RTS

N_WEST:     CMPA    #SOUTH
            BNE     N_SOUTH
            LDAA    #NORTH
            STAA    DIR
            RTS

N_SOUTH:    LDAA    #EAST
            STAA    DIR
            RTS                       
;/////////////////////////////////////////////////////////////


;*******************************************************************
;* Interrupt Vectors *
;*******************************************************************
            ORG         $FFFE
            DC.W    Entry             ; Reset Vector
            ORG         $FFDE
            DC.W    TOF_ISR           ; Timer Overflow Interrupt Vector
