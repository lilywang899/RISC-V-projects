.section .rodata          # Read-only data section for constants / lookup tables
.align 4

LedLUT:
    .word 0x400, 0x800, 0x40000, 0x80000, 0x100000          # GPIO 10, 11, 18, 19
    .word 0x200000, 0x400000, 0x800000    # GPIO 20, 21, 22, 23

.section .text
.align 4
.globl _start

_start:
   
    # GPIO Control Registers Memory Mapping
    # Refer to lab manual or SiFive FE310-G002 Manual v1p5
    # Define the GPIO control register base address and offsets
    # (Output enable, output value, input enable, input value, etc.)
    .equ GPIO_BASE_CTRL_ADDR,   0x10012000    # Base address for the GPIO control registers
    .equ GPIO_OUTPUT_EN,        0x08          # address offset for enabling GPIO outputs
    .equ GPIO_OUTPUT_VAL,       0x0C          # address offset for writing to GPIO outputs

    # Define GPIO Pin Mapping for LEDs (8 LEDs in LED bar, LED6)

    .equ GPIO_LEDBAR_PINS,  0x00FC0C00      # LED Bar Pins (8) (bits 10-11, 18-25)
    .equ GPIO_PUSH_AND_LEDS, 0x00FC3E3F      # All LED Pins (15)
        # Define GPIO Pin Mapping for Pushbuttons (S1, S2, and both)
    .equ GPIO_PUSH_1, 0x1000            # push button 1
    .equ GPIO_PUSH_2, 0x2000            # push button 2
    .equ GPIO_PUSH_BOTH, 0x3000         # both push buttons
    .equ GPIO_INPUT_EN, 0x04            # push button input enable
    .equ GPIO_INPUT_VAL, 0x0

    # Configure the GPIO Outputs for all LEDs

    li t2, GPIO_LEDBAR_PINS         # loads bitmask for all LED pins and push buttons
    li s0, GPIO_BASE_CTRL_ADDR       # loads base address for GPIO control
    la s1, LedLUT
    sw t2, GPIO_OUTPUT_EN(s0)        # writes LED pin bitmask to output enable register, enables all LEDs as GPIO outputs

    # Configure the GPIO Inputs for the pushbuttons used (S1, S2, or both)
    li s2, GPIO_PUSH_1
    li s3, GPIO_PUSH_2
    li t0, GPIO_PUSH_BOTH
    sw t0, GPIO_INPUT_EN(s0)


    # Turn off all LEDs
    sw zero, GPIO_OUTPUT_VAL(s0)     # writes 0 to output value register, turns off all LEDs
   
# ----------------------Initialize the pseudo-random number generator-----------------------
InitRandomNum:
    # Sets a7 to a 16-bit non-zero value; only the PRNG subroutine should modify a7
    li a7, 0x1

# -------------------Task 1: LED Binary Counter and GPIO Verification----------------------
Check_Task:
    lw t0, GPIO_INPUT_VAL(s0)              
    and t0, s3, t0                   # isolate push_button_2 value
    beqz t0, Task_2                    # if t0, button was pushed, go to Task_2

Task_1_Init:
    li t0, 0x0                       # led counter is initialized to 0
    li t1, 0xFF                      # max counter value
    sw zero, GPIO_OUTPUT_VAL(s0)     # turns off all LEDs
    li a3, 1                         # mask

Task_1:
    li a0, 0x0                       # number of shifts
    li a1, 0x0                       # counter binary display
    mv a2, t0                        # store t0 (counter) to a2

    addi sp, sp, -16
    sw t0, 0(sp)
    sw t1, 4(sp)
    jal ra, counter_to_bin
    lw t0, 0(sp)
    lw t1, 4(sp)
    addi sp, sp, 16

    sw a1, GPIO_OUTPUT_VAL(s0)       # display counter in binary
   
    li a0, 0xC3500                   # delay - this is 16MHz/10 = 1.6MHz to hex = 0x186A00 then / 2 = 0xC3500
    jal ra, Delay                    # call delay
   
    addi t0, t0, 1                   # increment counter by 1
    blt t1, t0, Task_1_Init          # branch to Task_1_Init (resetting led counter) if led counter > 0xFF
    sw zero, GPIO_OUTPUT_VAL(s0)     # turn off all LEDs
    j Task_1                         # get to next counter value

counter_to_bin:
    addi sp, sp, -8
    sw ra, 0(sp)
    shifting:
        beqz a2, done_shift                 # if a2 (led counter) == 0, increment
        and t0, a2, a3                      # t0 = a2 and mask (a3)
        srli a2, a2, 1                      # shift a2 right by one bit
        bnez t0, get_led                    # if mask is 1

        addi a0, a0, 1                      # increment a0
        j shifting

done_shift:
    lw ra, 0(sp)
    addi sp, sp, 8
    ret

get_led:
    slli t0, a0, 2               # t0 stores correct 4-bit offset
    add t0, s1, t0               # t0 stores LedLUT address of corresponding bit LED
    lw t0, 0(t0)                 # get bit LED address from LedLUT
    or a1, t0, a1                # add address of bit LED to LED counter display val
    addi a0, a0, 1               # increment shift counter
    j shifting                   # check next bit LED from counter val

# ----------------------------------Task 2: Reflex Meter-----------------------------------
Task_2:
    sw zero, GPIO_OUTPUT_VAL(s0)         # writes 0 to output value register, turns off all LEDs

    jal ra, RandomNum                    # generate 16-bit pseudorandom number
    jal ra, Scale                        # scale pseudorandom number
    jal ra, Delay      

    li a1, 0x0                           # counter binary display
    li s4, 0x0                           # reaction time counter
    li t2, 0xff                          # 8-bits mask
    li t3, 0x4                           # shift reaction 4 times (32 bits)  

    li t0, 0x200000                      # LED_6 address
    sw t0, GPIO_OUTPUT_VAL(s0)           # turn on LED_6

    check_button:
        lw t0, GPIO_INPUT_VAL(s0)           # check if button pressed            
        and t0, s2, t0
        beqz t0, display_reaction_time      # stop counter and display reaction time if button pressed
        li a0, 800                          # 0.1 msec delay      
        jal ra, Delay
        addi s4, s4, 1                      # increment reaction time counter
        j check_button

    display_reaction_time:
        sw zero, GPIO_OUTPUT_VAL(s0)        # turns off all LEDs
        beqz t3, restart_test               # restart reaction test
        and a2, s4, t2                      # a2 holds 8-bits display                
        srli s4, s4, 8                      # shift reaction time counter
        addi t3, t3, -1                     # decrement shift reaction counter
       
        addi sp, sp, -16
        sw t2, 0(sp)
        sw t3, 4(sp)

        li a0, 0x0                           # number of shifts      
        li a1, 0x0                           # counter binary display      
        li a3, 1                             # mask    
        jal ra, counter_to_bin
        lw t2, 0(sp)
        lw t3, 4(sp)          
        addi sp, sp, 16

        sw a1, GPIO_OUTPUT_VAL(s0)   # display LED counter val
        li a0, 16000000              # 2 second delay between each 8 bits of the reaction time value
        jal ra, Delay

        j display_reaction_time      # get to next counter value


restart_test:
    li a0, 0x2625A00                # 5s delay
    jal ra, Delay
    j Task_2





# ----------------------------------------Scaling-------------------------------------------
# Scaling the random number generated (a7) between 2 and 10 sec
Scale:

    li t0, 16000000             # 2s
    li t1, 131070               # max number generated from pseudo random function if a7 was 0xffff as input to function
    li t2, 64000000             # range of 2s to 10s
    div t3, a7, t2              # get proportion of 16-bit number, if a7=131070, t3=1
    mul t3, t3, t2              # translate scale to 2s to 10s, t3=64000000
    add a0, t3, t0              # if a7=131070, get 10s      
    ret

# -------------------------Pseudo-Random Number Generator------------------------------
# Register a7 will hold the generated random number
# You may read this register anywhere in your program.
# Important: Only this subroutine should write to a7.
RandomNum:
    addi sp, sp, -16
    sw ra, 12(sp)                  # Save return address

    li s4, 0x8000                  # Select bit 15 of a7
    and t1, a7, s4                 # Extract bit 15

    li s4, 0x2000                  # Select bit 13 of a7
    and t3, a7, s4                 # Extract bit 13

    slli t3, t3, 2                 # Shift extracted bit 13 left by 2
    xor t3, t1, t3                 # Combine with extracted bit 15

    li s4, 0x1000                  # Select bit 12 of a7
    and t1, a7, s4                 # Extract bit 12

    slli t1, t1, 3                 # Shift extracted bit 12 left by 3
    xor t3, t3, t1                 # Combine with previous result

    andi t1, a7, 0x0400            # Select bit 10 of a7
    slli t1, t1, 5                 # Shift bit 10 left by 5
    xor t3, t3, t1                 # Combine with previous result

    srli t3, t3, 15                # Shift result right by 15
    slli a7, a7, 1                 # Shift a7 left by 1
    or a7, a7, t3                  # Update a7 with new pseudo-random value

    lw ra, 12(sp)                  # Restore return address
    addi sp, sp, 16                # Restore stack pointer
    ret                             # Return from subroutine

# ---------------------------- DELAY ROUTINES -----------------------
Delay:
    addi a0, a0, -1         # decrement counter by 2 since the addi and bnez each take one clock cycle
    bnez a0, Delay
    ret

End:
    .end