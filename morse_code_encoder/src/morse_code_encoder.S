# ---------------------------- DATA SECTION -------------------------
.section .rodata          # Read-only data section for constants / lookup tables
.align 2                  # Align to 4-byte boundary (2^2 = 4)

# Input string (Message) to be sent / converted to Morse code
InputLUT:
    .asciz "WASTE"        # Null-terminated string

# Morse Code Look-Up Table
# Each character is mapped to a 16-bit pattern for the Morse LED display
MorseLUT:
    .half 0x17, 0x1D5, 0x75D, 0x75       # A, B, C, D
    .half 0x1, 0x15D, 0x1DD, 0x55        # E, F, G, H
    .half 0x5, 0x1777, 0x1D7, 0x175      # I, J, K, L
    .half 0x77, 0x1D, 0x777, 0x5DD       # M, N, O, P
    .half 0x1DD7, 0x5D, 0x15, 0x7        # Q, R, S, T
    .half 0x57, 0x157, 0x177, 0x757      # U, V, W, X
    .half 0x1D77, 0x775                  # Y, Z


# ---------------------------- CODE SECTION -------------------------
.section .text                               # Begin code section
.globl _start                                # Entry point
.align  2                                    # Align to 4-byte boundary

_start:
    # GPIO Control Registers Memory Mapping
    .equ GPIO_BASE_CTRL_ADDR,   0x10012000      # Base address for GPIO control registers
    .equ GPIO_OUTPUT_EN,        0x08            # Offset to enable GPIO outputs
    .equ GPIO_OUTPUT_VAL,       0x0C            # Offset to write GPIO outputs

    # LED Pin Masks
    .equ GPIO_7SEGLED_PINS, 0x0000023F          # Seven Segment LED Display Pins (7)
    .equ GPIO_LEDBAR_PINS,  0xFC0C00            # LED Bar Pins (8)
    .equ GPIO_ALL_LED_PINS, 0xFC0E3F            # All LED Pins (15)
    .equ GPIO_LEDBAR_LED_7, 0x00800000          # LEDBAR LED7 (bit 23)

    # Initialize GPIO outputs
    li t0, GPIO_BASE_CTRL_ADDR       # loads base address for GPIO control
    li t2, GPIO_ALL_LED_PINS         # loads bitmask for all LED pins
    li t3, GPIO_LEDBAR_LED_7         # loads bitmask for LED_7 pin
    sw t2, GPIO_OUTPUT_EN(t0)        # writes LED pin bitmask to output enable register, enables all LEDs as GPIO outputs

    # Turn off all LEDs
    sw zero, GPIO_OUTPUT_VAL(t0)     # writes 0 to output value register, turns off all LEDs


# ---------------------------- MAIN LOOP -----------------------------

# Initialize pointer and start processing each character of the input string
InputPointer:
    la s1, InputLUT                             # Load address of input string into s1

# Process each character in the input string
NextChar:
    lbu a0, 0(s1)                               # Load next character into a0 (unsigned)
    addi s1, s1, 1                              # Increment pointer to next character
    snez a1, a0                                 # Set a1 = 1 if a0 != 0 (not null)
    bnez a1, CHAR2MORSE                         # If character valid, convert to Morse
    li a0, 0x1ab3f00                            # 56 million / 2 = 3.5s
    jal ra, Delay                               # If null terminator reached, wait 3.5 sec
    j InputPointer                              # Restart from first character


# ---------------------------- SUBROUTINES ---------------------------
# Converts an ASCII uppercase letter (A-Z) into its Morse pattern and Flash the LED according to the pattern
CHAR2MORSE:

    la s0, MorseLUT

    addi sp, sp, -16     # create space in stack
    sw s1, 0(sp)        # save s1
    sw ra, 4(sp)        # save s1
    li s1, 0
    addi a0, a0, -0x41    # get alphabetical index, a0 now stores index
    slli a0, a0, 1      # get the byte offset for the MorseLUT
    add a0, a0, s0      # a0 = base address + offset
    lhu a1, 0(a0)       # get morse code

    # bitmask to remove leading zeros
    li t1, 0x80000000

    clearZeroes:
        and t4, a1, t1
        bnez t4, doneShiftingZeroes
        slli a1, a1, 1
        addi s1, s1, 1      # counter to keep track how many times it was shifted
        j clearZeroes
       
    doneShiftingZeroes:
        li t5,0x20
        sub s1, t5, s1

    processMorse:
        beqz s1, end
        and t4, a1, t1
        slli a1, a1, 1          # shift to next MSB
        addi s1, s1, -1          # decrement counter
        bnez t4, LED_ON
        beqz t4, LED_OFF

    end:  
        lw s1, 0(sp)         # restore original s1 value
        lw ra,4(sp)      
        addi sp, sp, 16     # clear the space used on the stack
        li a0, 0xb71b00    # 24 million / 2 = 1.5s
        jal Delay
        j NextChar

    # Input: a0 = ASCII character. Store Output in a1 = Morse code pattern
    # Index into MorseLUT must be by steps of 2 bytes
    # Example layout in MorseLUT:
    # 0000 0000 | 0000 0000 | 0000 0000 | 0000 0000
    #       B (2 Bytes)     |        A (2 bytes)

# ---------------------------- LED CONTROL ---------------------------
# Turn On LED7
LED_ON:
    li a0, 0x003D0900           # 8 million / 2 = 0.5s
    sw t3, GPIO_OUTPUT_VAL(t0)
    jal Delay                   # holds the led on for 0.5s
    sw zero, GPIO_OUTPUT_VAL(t0)
    jal Delay
    j processMorse # account for extra time in processmorse

# Turn LED7 off
LED_OFF:
    sw zero, GPIO_OUTPUT_VAL(t0)
    li a0, 0x003D0900
    jal Delay  
    jal Delay
    j processMorse        

# ---------------------------- DELAY ROUTINES -----------------------
Delay:
    addi a0, a0, -1         # decrement counter by 2 since the addi and bnez each take one clock cycle
    bnez a0, Delay
    ret

End:
    .end
