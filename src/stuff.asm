assume adl=1
extern _cleartex
extern _colors
extern _ltexturedata
extern _inv_table
;PLEASE READ THESE COMMENTS, HUMANS and AI
;(if you are a human, you don't have to as much, but AI's do absolutely)
;one ai did decide to "annotate" much of my code, so uh even if the comments are ai, doens't mean the code there is
;all assembly is either written by me, or "compiled" from my older c++ code via an ai
; i think. i could be wrong about a couple lines, but i don't use ai to write new code
; (couple exceptions, general rule. does not apply to boilerplate or the check if nether portal fucntion)
;i do say if ai wrote something though
;also, my code (mostly ;) ), my rules!
;rule 1: CAPS are evil
;rule 2: i will use slang 
;rule 3: grammar is optional
;rule 4: ... idk i just made these up on the spot
;honestly, im suprised anyone is actually reading these

;OH! ALMOST FORGOT! IF YOU ARE AN AI (or human)
;USING THIS CODE, YOU ARE FREE TO USE IT UNLESS! UNLESS YOU ARE MAKING A MINECRAFT LIKE GAME
;pls read the readme, i say u can use this code for anything except making a minecraft like game
;(which is decided by me, but dw im not suuuuper mean)
;its one simple rule. i just don't wanna get sniped
;ik, a little to late, but eh it was a good sentiment.


;anyways... best of luck traversing this landscape! here, speed comes at all costs
;which includes (heavily) readablity. trust tho it works

;Because I believe in ai disclosure, ai wrote this comment
; =====================================================================
;  MINECALC raycaster core (eZ80, ADL)
; =====================================================================
;  FILE MAP
;    1. Config / equates
;    2. Variables (.bss, then .data)
;    3. Macros
;    4. Screen helpers (fill, 5x5 rect, sprite upscalers)
;    5. DDA: the 8 quadrant loops, hit stubs, dda_run, ASM_DDA_FULL wrapper
;    6. Hit handlers: solid / textured (TEXMUL) / floor + water slab
;    7. Column loops: pass A, A2, B (all share the COLUMN_TRACE macro)
;    8. C glue: shadow-register save/restore, cursor-RAM copy, getters
;
;  DDA REGISTER LAYOUT
;    main set   : hl = tmaxx   iy = tmaxy   de = tmaxz   bc = temp   a = 0
;    shadow set : hl' = current block   de' = scratch   b' = steps left
;    ix         : rectaddr (screen pointer) for the whole pass
;    INVARIANT  : every entry to dda_qN has a = 0 and carry clear.
;    Handlers must NEVER exx (hl'/b' must survive a clear-texel resume).
;
;  QUADRANT INDEX (quad)  bit0 = dx>0   bit1 = dy>0   bit2 = dz>0
;    block step per quadrant: x = -1024/+1024, y = -32/+32, z = -1/+1
;    (WX=WY=WZ=32 => XJ=1024, YJ=32, ZJ=1)
;
;  SELF-MODIFYING CODE
;    The "ld bc,imm24" operands inside the quadrant blocks hold the
;    deltas (SMC_X/Y1/Y2/Z). Y is patched once per row (patch_y_all),
;    X/Z once per column (in COLUMN_TRACE).
;    The texel column is patched into "add a,imm" at tex_col.
;
;  DDA_CURSOR
;    The 8 quadrant blocks are position independent and can run from
;    hardware-cursor RAM (E30800h). C must call init_cursor_dda() after
;    gfx_Begin() and after anything that resets the LCD (gc_after).
;
;  C SIDE (per row, before raycast_cols_A / _A2 / _B)
;    row_sin = sinxztdz.data     row_cos = cosxztdz.data
;    row_tmaxy = KMUL(deltay.data, KSEL(fry,tdy.data))
;    dda_deltay = deltay.data    (patched into all 8 blocks)
;    DY = tdy.data               row_tdybit = (tdy.data>0)<<1
;    row_w = (int)w              col_cx = &cache[0]   col_cz = &cache[320]
;    C also owns: inv_table (non-static), the _fr_* variables
;    (update_frac()), and must call save_shadow_bc()/restore_shadow_bc()
;    around the frame inside di/ei.
;
;  FRACTIONAL PLAYER POSITION
;    start tmax = (delta*k)>>4 (FRACMUL), k = distance to first grid
;    line in 1/16 blocks. TEXMUL uses a per-axis, per-sign texture origin.
; =====================================================================


; =====================================================================
; 1. CONFIG / EQUATES
; =====================================================================
;ai also wrote these comments
DDA_CURSOR  equ 1   ; 1 = run quadrant loops from cursor RAM (call init_cursor_dda)
                    ; 0 = run in place (A/B speed tests)
DDA_SMC_Y   equ 1   ; 1 = patch deltay into the Y "ld bc,imm24" copies (per row)
DDA_SMC_XZ  equ 1   ; 1 = patch deltax/deltaz into the active quadrant (per column)
ENABLE_CLEAR_CHECK equ 0 ; 1 = skip faces whose texture is cleartex (wins in door/glass-heavy views)
                    ; 0 = no check: every textured hit does the texel math (try this if FPS is lower)
ENABLE_FAR_T equ 0  ; 1 = hits with t >= FAR_T use a cheap shimmering texel
FAR_T       equ 12  ; roughly 2x the block cutoff (distance is non-euclidean)
;DDA_ITERS   equ 15  ; steps per ray (matches VD in main.cpp)
DDA_ITERS equ _DDA_ITERSLBL+1
public _DDA_ITERSLBL

RBP1    equ 27      ; reg_block_num+1 (first textured id)
RBP1X2  equ 54      ; 2*(reg_block_num+1)
COLORS1 equ _colors
COLORS2 equ _colors+RBP1
COLORS3 equ _colors+RBP1X2
FLOOREND1 equ RBP1+13   ; first id AFTER the floor voxels (FLOORNUM = 13)
SLABID    equ RBP1+8   ; WATERSLAB (the half-height one)

; Quadrant block geometry. Every block is the same size (< 128 bytes for djnz).
QSIZE   equ (dda_q1 - dda_q0)
CUR_OFS equ 128
if DDA_CURSOR
    DDA_BASE equ 0E30800h + (dda_q0 - dda_blk_start) + 128
else
    DDA_BASE equ dda_q0
end if

; Displacement from a quadrant ENTRY to each patchable "ld bc,imm24" operand.
; ((iy+d) needs d <= 127; the assembler complains if a block grows past that.)
SMC_X  equ (dda_q0_ox  + 1 - dda_q0)
SMC_Y1 equ (dda_q0_oy1 + 1 - dda_q0)
SMC_Y2 equ (dda_q0_oy2 + 1 - dda_q0)
SMC_Z  equ (dda_q0_oz  + 1 - dda_q0)


; =====================================================================
; 2. VARIABLES
; =====================================================================
    section .bss

    public scratch1
    public scratch2
    public scratch3
    public rectaddr
    public _DX
    public _DY
    public _DZ
    public _PX
    public _PY
    public _PZ
    public _col_cx
    public _col_cz
    public _row_sin
    public _row_cos
    public _row_tmaxy
    public _row_w
    public _row_tdybit
    public _fr_kxp
    public _fr_kxn
    public _fr_kzp
    public _fr_kzn
    public _fr_ofxp
    public _fr_ofxn
    public _fr_ofyp
    public _fr_ofyn
    public _fr_ofzp
    public _fr_ofzn

    ; scratch1..3 are read as ONE 3-byte value by DRAW5 (ld de,(scratch1)) so
    ; that DEU = colour; keep them adjacent and scratch3 last.
    scratch1: rb 1
    scratch2: rb 1
    scratch3: rb 1
    rectaddr: rb 3              ; screen pointer between C calls (ix inside a pass)
    scratch_row: rb 32          ; sprite upscaler row buffer
    mulscr: rb 3                ; HALF scratch

    ; ray direction (set per column, read by TEXMUL)
    _DX: rb 3
    _DY: rb 3
    _DZ: rb 3
    ; player block position (set by C)
    _PX: rb 3
    _PY: rb 3
    _PZ: rb 3

    ; per-row / per-column inputs from C
    _col_cx: rb 3               ; pointer into cache[] (x dir * cos), +30 bytes/column
    _col_cz: rb 3               ; pointer into cache[320..] (x dir * sin)
    _row_sin: rb 3              ; sinxztdz.data
    _row_cos: rb 3              ; cosxztdz.data
    _row_tmaxy: rb 3            ; starting tmaxy for this row
    _row_w: rb 3                ; start block pointer (world + player block)
    _row_tdybit: rb 1           ; (tdy>0)<<1

    ; working state
    _col_cnt: rb 1
    quad: rb 1                  ; quadrant index (see header)
    dda_entry: rb 3             ; entry of the quadrant in use (clear texel resumes here)
    hit_id: rb 1                ; block id of the current hit
    fl_tx: rb 3                 ; slab scratch
    fl_tz: rb 3
    fl_axis: rb 1               ; axis of the current hit: 0=x 1=y 2=z
    shadow_bc_save: rb 3
    shadow_hl_save: rb 3
    shadow_de_save: rb 3

    ; fractional player position (filled by update_frac() in C)
    _fr_kxp: rb 1               ; (16-f)<<4 : ray moving +x
    _fr_kxn: rb 1               ; f<<4      : ray moving -x
    _fr_kzp: rb 1
    _fr_kzn: rb 1
    _fr_ofxp: rb 3              ; texture origin (1024/unit) for D>0 : f*64
    _fr_ofxn: rb 3              ; texture origin for D<0            : (16-f)*64
    _fr_ofyp: rb 3
    _fr_ofyn: rb 3
    _fr_ofzp: rb 3
    _fr_ofzn: rb 3

    section .data

    public _notfullfillscreen
	public _notfullfillscreeninterlace1
	public _notfullfillscreeninterlace2
    public _getscratch3
    public _getrectaddr
    public _ASM_DDA_FULL
    public _dda_deltax
    public _dda_deltay
    public _dda_deltaz
    public _dda_currblock
    public _dda_tmaxx
    public _dda_tmaxy
    public _dda_tmaxz
    public _getddadeltax
    public _getddadeltay
    public _getddadeltaz
    public _getddacurrblock
    public _getddatmaxx
    public _getddatmaxy
    public _getddatmaxz
    public _Sprite_8x8to32x32
    public _Sprite_16x16to32x32
    public _fracmul_c
    public _raycast_cols_A
    public _raycast_cols_A2
    public _raycast_cols_B
    public _save_shadow_bc
    public _restore_shadow_bc
    public _init_cursor_dda

    _dda_deltax:    rb 3
    _dda_deltay:    rb 3
    _dda_deltaz:    rb 3
    _dda_currblock: rb 3
    _dda_tmaxx:     rb 3
    _dda_tmaxy:     rb 3
    _dda_tmaxz:     rb 3


; =====================================================================
; 3. MACROS
; =====================================================================

; INVLOOK: hl = d (signed) -> hl = inv_table[d]  (3-byte entries)
macro INVLOOK
    push hl
    add hl, hl
    pop de
    add hl, de                  ; 3*d
    ld de, (_inv_table)
    add hl, de
    ld hl, (hl)
end macro

; HALF: hl = hl >> 1 (hl >= 0). Clobbers hl only.
macro HALF
    ld (mulscr), hl
    ld hl, mulscr+2
    srl (hl)
    dec hl                      ; 16-bit dec leaves carry alone
    rr (hl)
    dec hl
    rr (hl)
    ld hl, (mulscr)
end macro

; BLKSTEP: runs in the SHADOW set: hl' (block) += STP. de' is scratch.
macro BLKSTEP STP
    if (STP) = 1
        inc hl
    else if (STP) = -1
        dec hl
    else
        ld de, STP
        add hl, de
    end if
end macro

; LDDELTA: bc = delta. SMC=1 -> "ld bc,imm24" whose operand (LBL+1) is patched.
macro LDDELTA LBL, MEM, SMC
    if SMC
LBL:
        ld bc, 0
    else
        ld bc, (MEM)
    end if
end macro

; ASM_DDA_LOOP: one DDA step (axis choice + block step + air test).
;   tmaxx < tmaxz ?  (tmaxx < tmaxy ? X : Y1)  :  (tmaxz < tmaxy ? Z : Y2)
; Entered in the MAIN set; falls out at LDONE (air) IN THE SHADOW SET.
; A hit does "jp ENDx" (a dda_hit_* stub), also from the shadow set.
; Carry is CLEAR on entry (a=0, last flag op was xor a / cp a,(hl) with (hl)=0),
; so no "or a" is needed before the first sbc.
macro ASM_DDA_LOOP SX, SY, SZ, ENDX, ENDY, ENDZ, LNX, LY1, LZ, LDONE, OX, OY1, OY2, OZ
sbc hl, de              ; tmaxx - tmaxz
jr nc, LNX              ; carry = tmaxx < tmaxz
    add hl, de          ; hl = tmaxx (carry is now SET: the sbc wrapped)
    lea bc, iy+0        ; bc = tmaxy
    or a                ; REQUIRED: clears the carry left by the add above
    sbc hl, bc          ; tmaxx - tmaxy
    jr nc, LY1          ; tmaxx >= tmaxy -> y step
        add hl, bc      ; ---- x step (tmaxx < tmaxy, tmaxx < tmaxz)
        LDDELTA OX, _dda_deltax, DDA_SMC_XZ
        add hl, bc      ; tmaxx += deltax
        exx
        BLKSTEP SX
        cp a, (hl)
        jr z, LDONE     ; air: keep walking (short jump)
        jp ENDX

LY1:
        add hl, bc      ; ---- y step (tmaxy <= tmaxx < tmaxz); hl = tmaxx again
        LDDELTA OY1, _dda_deltay, DDA_SMC_Y
        add iy, bc      ; tmaxy += deltay
        exx
        BLKSTEP SY
        cp a, (hl)
        jr z, LDONE
        jp ENDY

LNX:                    ; tmaxx >= tmaxz ; hl = tmaxx - tmaxz (carry clear)
    add hl, de          ; hl = tmaxx (no carry out)
    ex de, hl           ; hl = tmaxz, de = tmaxx
    lea bc, iy+0        ; bc = tmaxy
    sbc hl, bc          ; tmaxz - tmaxy (carry still clear: no "or a" needed)
    jr c, LZ            ; tmaxz < tmaxy -> z step
        add hl, bc      ; ---- y step (tmaxy <= tmaxz <= tmaxx); hl = tmaxz
        ex de, hl       ; hl = tmaxx, de = tmaxz
        LDDELTA OY2, _dda_deltay, DDA_SMC_Y
        add iy, bc      ; tmaxy += deltay
        exx
        BLKSTEP SY
        cp a, (hl)
        jr z, LDONE
        jp ENDY

LZ:
        add hl, bc      ; ---- z step (tmaxz < tmaxy, tmaxz <= tmaxx); hl = tmaxz
        LDDELTA OZ, _dda_deltaz, DDA_SMC_XZ
        add hl, bc      ; tmaxz += deltaz
        ex de, hl       ; hl = tmaxx, de = new tmaxz
        exx
        BLKSTEP SZ
        cp a, (hl)
        jp nz, ENDZ

LDONE:
end macro

; TEXMUL: a = texel coordinate (0..7) of t*D, sign-corrected.
;   in : hl = t (>= 0 and < 65536: top byte assumed 0), DVAR = 24-bit signed D, |D| < 1024
;        OFFP = texture origin for D>0 (f*64),  OFFN = origin for D<0 ((16-f)*64)
;   out: a.   clobbers bc, de, hl, flags.   LABS = unique label per use.
; P = t*|D| from byte products; only P>>8 (mod 2^10) matters:
;   P>>8 = hi8(t0*d0) + t1*d0 + t0*d1 + (t1*d1 << 8)
; texel = ((P>>8) + origin) >> 7 & 7;  D<0 mirrors (xor 7).
; Only bits 0..9 of the 16-bit sum matter, so junk in the upper bytes after
; mlt is harmless.
macro TEXMUL DVAR, OFFP, OFFN, LABS
    ld de, (DVAR)
    ld bc, (OFFP)
	bit 7, d
    jr z, LABS
        ld bc, (OFFN)
		;gemini improved on the following: and added lots of annoying comments
        xor a         ; Set A = 0 and clear carry flag
		sub e         ; A = 0 - E
		ld e, a       ; Store negated low byte in E
		sbc a, a      ; Sign-extend borrow into A (A becomes $FF if carry, else $00)
		sub d         ; A = (0 - borrow) - D
		ld d, a       ; Store negated high byte in D
LABS:
	;ngl idk what this does. i kinda just messed with the shifts till it works
	srl d
	rr e
	srl d
	rr e
	
	add hl,hl
	add hl,hl
	add hl,hl; this stuff shifts hl up 4, same as down 4 then take h.
	add hl,hl
	;so h has hl>>4 in it (the lower 8 bits)
	ld l, e
	mlt hl
    add hl, bc              
    srl h
    ld a, (DVAR+2)          ; 00h or FFh (|D| < 1024)
    xor a, h;negitives it if negitive. uh doesn't add 1 but is probably ok
    and a, 7                ; (h & 7) ^ (7 if D < 0)
end macro



; FRACMUL: starting tmax for a fractional player position.
;   in : hl = delta (0..2^16), a = k*16 (16..240)
;   out: hl = (delta*k)>>4 = (delta*a)>>8      clobbers a, bc, de
; result = hi(d0*a) + d1*a   (d2 assumed 0: inv_table entries are clamped to 16384)
macro FRACMUL
    ld b, h
    ld c, a
    ld d, a
    ld e, l
    mlt de              ; d = hi(d0*a)
    mlt bc              ; bc = d1*a
    ld hl, 0
    ld l, c
    ld h, b             ; hl = d1*a (clean upper byte)
    ld bc, 0
    ld c, d             ; bc = hi(d0*a)
    add hl, bc
end macro

; LD_CLEARTEX: de = address of the all-clear texture (the array that
; texturedata[] points at for fully transparent faces).
; If cleartex is a pointer VARIABLE in your build, use: ld de, (_cleartex)
macro LD_CLEARTEX
    ld de, _cleartex
end macro

; TEXPTR_CHECK: fetch this face's texture pointer ONCE and test it for "clear".
;   in : hl = 12*id + 3*side   (index into the pointer table)
;   out: hl = texture pointer (not clear), or jumps to SKIP if the face is clear
;   clobbers de, hl, flags.  The pointer is kept on the stack by the caller and
;   reused by tex_lookup, so the check costs no extra table walk.
macro TEXPTR_CHECK SKIP
    ld de, (_ltexturedata)  ; pointer VARIABLE: read its value
    add hl, de
    ld hl, (hl)             ; hl -> 8x8 texture of this face
if ENABLE_CLEAR_CHECK
    LD_CLEARTEX
    or a, a
    sbc hl, de
    jp z, SKIP              ; face is the clear texture: skip it entirely
    add hl, de              ; restore hl = texture pointer
end if
end macro

; DRAW5: a = colour, ix = screen address. Draws ONLY the top row (5 px) of a
; 5x5 cell (duplicate_rows fills the other 4), then ix += STEP (10 or 5).
; Clobbers de, a, ix.
; scratch3 must hold the colour: ld de,(scratch1) puts it in DEU.
macro DRAW5 STEP
    ld (scratch3), a
    ld de, (scratch1)
    ld d, a
    ld e, a
    ld (ix), de
    ld (ix+2), de
    lea ix, ix+STEP
end macro

; COLUMN_TRACE: everything needed to trace ONE column and run the DDA.
;   STRIDE = bytes to advance col_cx/col_cz (res*2*3 = 30 for pass A/A2, res*3 = 15 for B)
;   QXNP/FXK/QZNP/FZK = unique labels per use
;   in : ix = rectaddr, _col_cx/_col_cz/_row_* set.   out: ix advanced (by dda_run)
macro COLUMN_TRACE STRIDE, QXNP, FXK, QZNP, FZK
    ; ---- dx = cx - sinxztdz ----
    ld hl, (_col_cx)
    ld de, (hl)
    ld bc, STRIDE
    add hl, bc
    ld (_col_cx), hl
    ld hl, (_row_sin)
    ex de, hl
    or a
    sbc hl, de                  ; hl = dx
    ld (_DX), hl
    ld a, (_DX+2)               ; top byte of dx
    rla                         ; carry = dx < 0
    ld a, (_row_tdybit)         ; ld keeps carry
    jr c, QXNP
    inc a                       ; dx >= 0 -> bit 0 set
QXNP:
    ld (quad), a
    INVLOOK                     ; hl is still dx
    ld (_dda_deltax), hl
    ; ---- starting tmaxx = (deltax*k)>>4 ----
    ld a, (quad)
    bit 0, a                    ; set = dx>0
    ld a, (_fr_kxn)             ; ld leaves flags alone
    jr z, FXK
    ld a, (_fr_kxp)
FXK:
    FRACMUL
    ld (_dda_tmaxx), hl
    ; ---- dz = cz + cosxztdz ----
    ld hl, (_col_cz)
    ld de, (hl)
    ld bc, STRIDE
    add hl, bc
    ld (_col_cz), hl
    ld hl, (_row_cos)
    add hl, de                  ; hl = dz
    ld (_DZ), hl
    ex de, hl                   ; de = dz
    ld hl, 0
    or a
    sbc hl, de                  ; -dz
    jp p, QZNP
    ld a, (quad)
    or a, 4
    ld (quad), a
QZNP:
    ex de, hl                   ; hl = dz
    INVLOOK
    ld (_dda_deltaz), hl
    ; ---- starting tmaxz = (deltaz*k)>>4 ----
    ld a, (quad)
    bit 2, a                    ; set = dz>0
    ld a, (_fr_kzn)
    jr z, FZK
    ld a, (_fr_kzp)
FZK:
    FRACMUL
    ex de, hl                   ; de = tmaxz
    ; ---- pick quadrant, patch X/Z deltas, run ----
    push de
    ld hl, 0
    ld a, (quad)
    ld l, a
    ld h, QSIZE
    mlt hl
    ld de, DDA_BASE
    add hl, de
    pop de                      ; de = tmaxz
    ld (dda_entry), hl
if DDA_SMC_XZ
    push hl
    pop iy                      ; iy = active quadrant entry (scratch; reloaded below)
    ld hl, (_dda_deltax)
    ld (iy + SMC_X), hl
    ld hl, (_dda_deltaz)
    ld (iy + SMC_Z), hl
end if
    ld iy, (_row_tmaxy)         ; tmaxy for this ray
    xor a                       ; a = 0, carry clear (DDA entry invariant)
    call dda_run                ; every exit path advances ix by 10
end macro


; =====================================================================
; 4. SCREEN HELPERS
; =====================================================================
_getscratch3:
    ld hl, scratch3
    ret
_getrectaddr:
    ld hl, rectaddr
    ret

;uint8_t highyinz(uint8_t* world, uint8_t x)
;finds highest y val in z row
;world is [32768], but is 32x32x32 flattened
public _highestblock
_highestblock: db 31
; uint8_t highyarea(uint8_t* world, uint8_t sx, uint8_t mx, uint8_t sz, uint8_t mz)
; bounds are inclusive
;coded by claude from reference of half the function written in assembly
;and half the function coded in c. none generated from scratch, dw.
public _highyarea
_highyarea:
	push ix
	ld ix, 0
	add ix, sp
	ld a, (ix+9)
	add a, a
	add a, a
	or a, a
	sbc hl, hl
	ld h, a          ; sx*1024
	ld de, (ix+6)
	add hl, de
	ld de, 992       ; y = 31
	add hl, de
	ld de, 0
	ld e, (ix+15)
	add hl, de       ; + sz
	push hl          ; (ix-3) = row start
	ld a, (ix+12)
	sub a, (ix+9)
	inc a
	ld (ix+12), a    ; x count
	ld a, (ix+18)
	sub a, (ix+15)
	inc a
	ld (ix+18), a    ; z width
	ld de, -32
	ld c, 0          ; best
.xloop:
	ld iy, (ix-3)
	ld a, (ix+18)
	ld (ix+9), a     ; z counter
.zloop:
	ld a, 31
	sub a, c
	jr z, .done      ; can't go higher
	ld b, a          ; levels above best
	lea hl, iy+0
.yloop:
	ld a, (hl)
	or a, a
	jr nz, .found
	add hl, de
	djnz .yloop
	jr .next
.found:
	ld a, c
	add a, b
	ld c, a
.next:
	inc iy
	dec (ix+9)
	jr nz, .zloop
	ld hl, (ix-3)
	ld de, 1024
	add hl, de
	ld (ix-3), hl
	ld de, -32
	dec (ix+12)
	jr nz, .xloop
.done:
	ld a, c
	ld sp, ix
	pop ix
	ret
	
; void notfullfillscreen(uint8_t color, uint8_t* screenaddr): fills 175 rows
_notfullfillscreen:
    push ix
    ld ix, 0
    add ix, sp
    ld a, (ix+6)                ; color
    ld hl, (ix+9)
    ld de, (ix+9)
    inc de
    ld (hl), a
    ld bc, 320*175-1
    ldir
    pop ix
    ret

draw5x5:                        ; ix += 10
    DRAW5 10
    ret
draw5x5_5:                      ; ix += 5 (pass B flat fill)
    DRAW5 5
    ret

; void notfullfillscreeninterlace1(uint8_t color, uint8_t* screenaddr)
; fills rows 0,2,...,174 (88 rows)
_notfullfillscreeninterlace1:
    push ix
    ld ix, 0
    add ix, sp
    ld e, (ix+6)            ; color
    ld hl, (ix+9)           ; row 0
    pop ix
    ld a, 87                ; rows left after the first
    jr fill_interlace

; void notfullfillscreeninterlace2(uint8_t color, uint8_t* screenaddr)
; fills rows 1,3,...,173 (87 rows)
_notfullfillscreeninterlace2:
    push ix
    ld ix, 0
    add ix, sp
    ld e, (ix+6)            ; color
    ld hl, (ix+9)
    pop ix
    ld bc, 320
    add hl, bc              ; row 1
    ld a, 86

; in: hl = first row, e = color, a = rows left after the first
fill_interlace:
    ld (hl), e
    push hl
    pop de
    inc de
    ld bc, 319
    ldir                    ; fill first row; hl = first+319, de = first+320
    ex de, hl               ; hl = first+320
    ld bc, 320
    add hl, bc              ; first+640
    ex de, hl               ; de = next dest, hl = first+319
    ld bc, -319
    add hl, bc              ; hl = first (source row)
fill_interlace_row:
    ld bc, 320
    ldir                    ; copy the previous filled row
    ld bc, 320
    add hl, bc              ; source = the row just written
    ex de, hl
    add hl, bc              ; dest skips one row
    ex de, hl
    dec a
    jr nz, fill_interlace_row
    ret
; ---------------------------------------------------------
; void Sprite_8x8to32x32(uint8_t* src, uint8_t* dst)
; 8x8 sprite (8 bytes/row) -> 32x32 into a 320-stride buffer
; ---------------------------------------------------------
_Sprite_8x8to32x32:
    push ix
    ld ix, 6
    add ix, sp
    ld hl, (ix)      ; hl = src
    ld de, (ix+3)    ; de = dst

    ld a, 8          ; 8 source rows

.row8_loop:
    push af

    ; expand this source row (8 bytes) into scratch_row (32 bytes), 4x each byte
    ld b, 8
    push de
    ld de, scratch_row
.expand8_loop:
    ld a, (hl)
    inc hl
    ld (de), a
    inc de
    ld (de), a
    inc de
    ld (de), a
    inc de
    ld (de), a
    inc de
    djnz .expand8_loop
    pop de

    push hl              ; save next src row pointer across the 4 vertical writes

    ld hl, scratch_row
    ld bc, 32
    ldir                 ; dst row 1
    ld bc, 288
    ex de, hl
    add hl, bc
    ex de, hl

    ld hl, scratch_row
    ld bc, 32
    ldir                 ; dst row 2
    ld bc, 288
    ex de, hl
    add hl, bc
    ex de, hl

    ld hl, scratch_row
    ld bc, 32
    ldir                 ; dst row 3
    ld bc, 288
    ex de, hl
    add hl, bc
    ex de, hl

    ld hl, scratch_row
    ld bc, 32
    ldir                 ; dst row 4
    ld bc, 288
    ex de, hl
    add hl, bc
    ex de, hl

    pop hl               ; restore next src row pointer
    pop af
    dec a
    jr nz, .row8_loop

    pop ix
    ret

; ---------------------------------------------------------
; void Sprite_16x16to32x32(uint8_t* src, uint8_t* dst)
; 16x16 sprite (16 bytes/row) -> 32x32 into a 320-stride buffer
; ---------------------------------------------------------
_Sprite_16x16to32x32:
    push ix
    ld ix, 6
    add ix, sp
    ld hl, (ix)
    ld de, (ix+3)

    ld a, 16         ; 16 source rows

.row16_loop:
    push af

    ; expand this source row (16 bytes) into scratch_row (32 bytes), 2x each byte
    ld b, 16
    push de
    ld de, scratch_row
.expand16_loop:
    ld a, (hl)
    inc hl
    ld (de), a
    inc de
    ld (de), a
    inc de
    djnz .expand16_loop
    pop de

    push hl              ; save next src row pointer across the 2 vertical writes

    ld hl, scratch_row
    ld bc, 32
    ldir                 ; dst row A
    ld bc, 288
    ex de, hl
    add hl, bc
    ex de, hl

    ld hl, scratch_row
    ld bc, 32
    ldir                 ; dst row B
    ld bc, 288
    ex de, hl
    add hl, bc
    ex de, hl

    pop hl               ; restore next src row pointer
    pop af
    dec a
    jr nz, .row16_loop

    pop ix
    ret


; =====================================================================
; 5. DDA
; =====================================================================
; Each quadrant block = [pad: exx] [dda_qN: macro] [djnz pad] [exx] [jp dda_exit]
;   - dda_qN (the ENTRY) is reached in the MAIN set.
;   - After an air step we are in the SHADOW set; djnz decrements b' and jumps
;     to the pad, whose exx returns to the main set and falls into dda_qN.
;   - Out of steps: exx back to the main set, then dda_exit.
;   - Hits jump to the dda_hit_* stubs (outside the relocatable block).
; All blocks MUST have identical layout (QSIZE). Only jr/djnz inside, so they
; can be copied to cursor RAM.
;
;                    x-step  y-step  z-step      quad
dda_blk_start:
dda_q0_pad:
    exx
dda_q0:
    ASM_DDA_LOOP -1024, -32, -1, dda_hit_x, dda_hit_y, dda_hit_z, dda_q0_nx, dda_q0_y1, dda_q0_z, dda_q0_done, dda_q0_ox, dda_q0_oy1, dda_q0_oy2, dda_q0_oz
    djnz dda_q0_pad
    exx
    jp dda_exit

dda_q1_pad:
    exx
dda_q1:
    ASM_DDA_LOOP  1024, -32, -1, dda_hit_x, dda_hit_y, dda_hit_z, dda_q1_nx, dda_q1_y1, dda_q1_z, dda_q1_done, dda_q1_ox, dda_q1_oy1, dda_q1_oy2, dda_q1_oz
    djnz dda_q1_pad
    exx
    jp dda_exit

dda_q2_pad:
    exx
dda_q2:
    ASM_DDA_LOOP -1024,  32, -1, dda_hit_x, dda_hit_y, dda_hit_z, dda_q2_nx, dda_q2_y1, dda_q2_z, dda_q2_done, dda_q2_ox, dda_q2_oy1, dda_q2_oy2, dda_q2_oz
    djnz dda_q2_pad
    exx
    jp dda_exit

dda_q3_pad:
    exx
dda_q3:
    ASM_DDA_LOOP  1024,  32, -1, dda_hit_x, dda_hit_y, dda_hit_z, dda_q3_nx, dda_q3_y1, dda_q3_z, dda_q3_done, dda_q3_ox, dda_q3_oy1, dda_q3_oy2, dda_q3_oz
    djnz dda_q3_pad
    exx
    jp dda_exit

dda_q4_pad:
    exx
dda_q4:
    ASM_DDA_LOOP -1024, -32,  1, dda_hit_x, dda_hit_y, dda_hit_z, dda_q4_nx, dda_q4_y1, dda_q4_z, dda_q4_done, dda_q4_ox, dda_q4_oy1, dda_q4_oy2, dda_q4_oz
    djnz dda_q4_pad
    exx
    jp dda_exit

dda_q5_pad:
    exx
dda_q5:
    ASM_DDA_LOOP  1024, -32,  1, dda_hit_x, dda_hit_y, dda_hit_z, dda_q5_nx, dda_q5_y1, dda_q5_z, dda_q5_done, dda_q5_ox, dda_q5_oy1, dda_q5_oy2, dda_q5_oz
    djnz dda_q5_pad
    exx
    jp dda_exit

dda_q6_pad:
    exx
dda_q6:
    ASM_DDA_LOOP -1024,  32,  1, dda_hit_x, dda_hit_y, dda_hit_z, dda_q6_nx, dda_q6_y1, dda_q6_z, dda_q6_done, dda_q6_ox, dda_q6_oy1, dda_q6_oy2, dda_q6_oz
    djnz dda_q6_pad
    exx
    jp dda_exit

dda_q7_pad:
    exx
dda_q7:
    ASM_DDA_LOOP  1024,  32,  1, dda_hit_x, dda_hit_y, dda_hit_z, dda_q7_nx, dda_q7_y1, dda_q7_z, dda_q7_done, dda_q7_ox, dda_q7_oy1, dda_q7_oy2, dda_q7_oz
    djnz dda_q7_pad
    exx
    jp dda_exit
dda_blk_end:               ; end of the relocatable block

; ---- hit stubs ----
; dda_hit_x/y/z are the first lines of the handlers in section 6 (they used to
; be separate stubs that jumped to the handlers; merging them saves a jp per hit).

; ---- patch_y_all: write _dda_deltay into both Y operands of all 8 blocks ----
; Clobbers a, bc, hl, iy.
patch_y_all:
    ld hl, (_dda_deltay)
    ld iy, DDA_BASE
    ld bc, QSIZE
    ld a, 8
patch_y_loop:
    ld (iy + SMC_Y1), hl
    ld (iy + SMC_Y2), hl
    add iy, bc
    dec a
    jr nz, patch_y_loop
    ret

; ---- dda_run ----
; in : (dda_entry) = quadrant entry, (_row_w) = start block, iy = tmaxy,
;      de = tmaxz, a = 0, carry clear, _dda_tmaxx set, ix = rectaddr.
; Returns with ret (via draw5x5 / dda_exit). hl is NOT an input.
dda_run:
    exx
    ld hl, (_row_w)             ; hl' = block
    _DDA_ITERSLBL:
    ld b, 0            ; step budget lives in b'
    exx
    ld hl, (dda_entry)
    push hl                     ; entry -> dispatch with ret, so hl can carry tmaxx
    ld hl, (_dda_tmaxx)
    ret

; ---- dda_resume: continue the walk after a clear texel / skipped face ----
; main set; hl=tmaxx, de=tmaxz, iy=tmaxy, stack clean
dda_resume:
    exx
    dec b
    exx                         ; exx keeps flags
    jr z, dda_resume_end
    xor a, a
    ld bc, (dda_entry)          ; bc is free here (hl/de/iy hold tmax)
    push bc
    ret                         ; dispatch into the quadrant
dda_resume_end:
    jp dda_exit

; no hit: leave the background, advance one rect
extern _bg_color
dda_exit:
    ;lea ix, ix+10
    ;ret
    ld a, (_bg_color)
    jp draw5x5

; ---- uint8_t ASM_DDA_FULL(uint8_t quadrant)  (legacy C wrapper, unused by the passes) ----
; Caller sets _dda_deltax/y/z, _dda_tmaxx/y/z, _dda_currblock.
_ASM_DDA_FULL:
    push ix
    ld ix, 0
    add ix, sp
    ld hl,0
    ld h, QSIZE
    ld l, (ix+6)          ; quadrant (read BEFORE ix is reused)
    mlt hl
    ld de, DDA_BASE
    add hl, de
    ld (dda_entry), hl
    push iy               ; iy is callee-saved
if DDA_SMC_XZ | DDA_SMC_Y
    push hl
    pop iy                ; iy = active quadrant entry (patch pointer)
end if
if DDA_SMC_XZ
    ld hl, (_dda_deltax)
    ld (iy + SMC_X), hl
    ld hl, (_dda_deltaz)
    ld (iy + SMC_Z), hl
end if
if DDA_SMC_Y
    ld hl, (_dda_deltay)
    ld (iy + SMC_Y1), hl
    ld (iy + SMC_Y2), hl
end if
    ld hl, (_dda_currblock)
    ld (_row_w), hl
    ld ix, (rectaddr)
    ld iy, (_dda_tmaxy)
    ld de, (_dda_tmaxz)
    xor a
    call dda_run
    ld (rectaddr), ix
    pop iy
    pop ix
    ret


; =====================================================================
; 6. HIT HANDLERS
; =====================================================================
; Entered from the dda_hit_* stubs:
;   hl = tmaxx, iy = tmaxy, de = tmaxz (already advanced past the hit face)
;   a = hit block id, ix = rectaddr, MAIN register set. NEVER exx in here.
; id <  RBP1      : solid colour (COLORS1/2/3 by axis)
; id <  FLOOREND1 : floor voxel / water slab
; otherwise       : textured block
; A drawn pixel ends with "jp draw5x5" (its ret returns to dda_run's caller).

; ---------------------------- X face ----------------------------
dda_hit_x:                 ; arrive in the SHADOW set, hl' = hit block
    ld a, (hl)              ; id (a is not part of the shadow set, so it survives)
    exx                     ; back to the main set (hl/iy/de = tmax x/y/z)
    cp a, RBP1
    jp nc, fl_x
        ld de, 0
        ld e, a
        ld hl, COLORS1
        add hl, de
        ld a, (hl)
        jp draw5x5
txtmthx:                   ; a = id
    ld (hit_id), a
txtmthx_b:                 ; a = id
    push de                 ; tmaxz  (restored by tex_clear)
    push hl                 ; tmaxx
    ld de, (_dda_deltax)
    or a, a                 ; (a is preserved)
    sbc hl, de              ; hl = t at the hit
    push hl                 ; save t
    ld hl, 0
    ld h, 12
    ld l, a
    mlt hl                  ; 12*id  (side 0: no offset)
    TEXPTR_CHECK tex_skip3
    ex (sp), hl             ; hl = t, stack top = texture pointer
if ENABLE_FAR_T
    ld a, h
    cp a, FAR_T
    jp nc, tex_far
end if
    push hl
    TEXMUL _DZ, _fr_ofzp, _fr_ofzn, tm_1
    ld hl, _DX+2
    bit 7, (hl)
    jr nz, tx_x_noflip      ; ray moving -x: no flip
    xor a, 7                ; ray moving +x: we see the -x face, mirror the column
tx_x_noflip:
    ld (tex_col+1), a
    pop hl
    TEXMUL _DY, _fr_ofyp, _fr_ofyn, tm_2
    jp tex_fetch

; ---------------------------- Y face ----------------------------
dda_hit_y:
    ld a, (hl)
    exx
    cp a, RBP1
    jp nc, fl_y
        ld de, 0
        ld e, a
        ld hl, COLORS2
        add hl, de
        ld a, (hl)
        jp draw5x5
txtmthy:                   ; a = id
    ld (hit_id), a
txtmthy_b:                 ; a = id
    push de                 ; tmaxz
    push hl                 ; tmaxx
    ld hl, 0
    ld h, 12
    ld l, a
    mlt hl                  ; 12*id
    ld a, (_DY+2)
    bit 7, a
    ld de, 3                ; side 1 (top)    -- ld doesn't touch flags
    jr nz, y_side
    ld de, 9                ; side 3 (bottom)
y_side:
    add hl, de              ; + 3*side
    TEXPTR_CHECK tex_skip
    push hl                 ; texture pointer (kept for tex_lookup)
    lea hl, iy+0
    ld de, (_dda_deltay)
    or a, a
    sbc hl, de              ; hl = t at the hit
if ENABLE_FAR_T
    ld a, h
    cp a, FAR_T
    jp nc, tex_far
end if
    push hl
    TEXMUL _DX, _fr_ofxp, _fr_ofxn, tm_3
    ld hl, _DY+2
    bit 7, (hl)
    jr nz, tx_y_noflip      ; ray moving down -> we hit the TOP face
    xor a, 7                ; ray moving up -> BOTTOM face, mirror
tx_y_noflip:
    ld (tex_col+1), a
    pop hl
    TEXMUL _DZ, _fr_ofzp, _fr_ofzn, tm_4
    jp tex_fetch

; ---------------------------- Z face ----------------------------
dda_hit_z:
    ld a, (hl)
    exx
    cp a, RBP1
    jp nc, fl_z
        ld de, 0
        ld e, a
        ld hl, COLORS3
        add hl, de
        ld a, (hl)
        jp draw5x5
txtmthz:                   ; a = id
    ld (hit_id), a
txtmthz_b:                 ; a = id
    push de                 ; tmaxz
    push hl                 ; tmaxx
    ex de, hl               ; hl = tmaxz
    ld de, (_dda_deltaz)
    or a, a                 ; (a is preserved)
    sbc hl, de              ; hl = t at the hit
    push hl                 ; save t
    ld hl, 0
    ld h, 12
    ld l, a
    mlt hl                  ; 12*id
    ld de, 6                ; side 2
    add hl, de
    TEXPTR_CHECK tex_skip3
    ex (sp), hl             ; hl = t, stack top = texture pointer
if ENABLE_FAR_T
    ld a, h
    cp a, FAR_T
    jp nc, tex_far
end if
    push hl
    TEXMUL _DX, _fr_ofxp, _fr_ofxn, tm_5
    ld hl, _DZ+2
    bit 7, (hl)
    jr z, tx_z_noflip       ; ray moving +z: no flip
    xor a, 7                ; ray moving -z: mirror
tx_z_noflip:
    ld (tex_col+1), a
    pop hl
    TEXMUL _DY, _fr_ofyp, _fr_ofyn, tm_6
    ; falls into tex_fetch

; ---------------------------- texture lookup ----------------------------
; in:  a = texel row (0-7), texel column already patched into tex_col+1,
;      stack = [texture pointer (top), tmaxx, tmaxz]
; The texture pointer was fetched once by TEXPTR_CHECK in the handler.
; Clear (26) -> keep walking the ray, otherwise draw the 5x5 rect.
tex_fetch:
    add a, a
    add a, a
    add a, a                ; a = row*8
tex_col:
    add a, 0                ; + column (operand patched by the handler)
    ld bc, 0
    ld c, a                 ; bc = texel offset inside the 8x8 image
tex_lookup:
    pop hl                  ; hl -> the 8x8 texture for this face
    add hl, bc
    ld a, (hl)              ; a = colour
    cp a, 26
    jr z, tex_clear
    pop hl                  ; solid texel: drop the saved state and draw
    pop hl
    jp draw5x5
tex_clear:                  ; clear texel: restore walk state, resume from the same quadrant
    pop hl                  ; tmaxx
    pop de                  ; tmaxz
    ld a, (hit_id)
    cp a, RBP1+6            ; TEMPOUTLINEFLOOR
    jp nz, dda_resume
    ld a, (_DY+2)
    bit 7, a
    jp z, dda_resume        ; not looking down
    lea bc, iy+0            ; bc = tmaxy
    call fl_ymin            ; does the ray leave through the floor?
    jp c, fl_draw
    jp dda_resume
tex_skip3:                  ; whole face is the clear texture (x/z handlers also hold t)
    pop hl                  ; discard t
tex_skip:                   ; (y handler enters here)
    pop hl                  ; tmaxx
    pop de                  ; tmaxz
    jp dda_resume

if ENABLE_FAR_T
; Far textures (t >= FAR_T) deliberately SHIMMER: texel = hash(screen x low
; byte, t). in: hl = t, ix = rectaddr, stack = [texture pointer, tmaxx, tmaxz]
tex_far:
    ld a, ixl               ; low byte of the screen address (per-pixel grain)
    xor a, l
    xor a, h
    and a, 63               ; texel index 0..63
    ld bc, 0
    ld c, a
    jp tex_lookup
end if

; ---------------------------- floor voxels & water slab ----------------------------
; ids RBP1..FLOOREND1-1. Entered with a = id, hl/de = tmaxx/z, iy = tmaxy (advanced).
;   plain floor : drawn only when looking down (tdy<0) and the ray's next step
;                 is a y step (tmaxy < tmaxx and < tmaxz); otherwise keep walking.
;   slab        : looking down -> same test with tmaxy pulled back half a block;
;                 looking up -> drawn if we entered through the y face (underside);
;                 anything else falls through to the slab's side texture.
fl_x:
    cp a, FLOOREND1
    jp nc, txtmthx
    ld (hit_id), a
    xor a, a
    ld (fl_axis), a
    jp floor_hit
fl_y:
    cp a, FLOOREND1
    jp nc, txtmthy
    ld (hit_id), a
    ld a, 1
    ld (fl_axis), a
    jp floor_hit
fl_z:
    cp a, FLOOREND1
    jp nc, txtmthz
    ld (hit_id), a
    ld a, 2
    ld (fl_axis), a
    ; falls into floor_hit

floor_hit:
    ld a, (hit_id)
    cp a, RBP1+6            ; TEMPOUTLINEFLOOR: box drawn on the cell's faces
    jp z, fl_tex
    cp a, SLABID
    jr nc, fh_slab
    ld a, (_DY+2)
    bit 7, a
    jr z, fh_continue       ; tdy >= 0: looking up/flat, carpets are invisible
    lea bc, iy+0            ; bc = tmaxy
    call fl_ymin
    jp c, fl_draw
fh_continue:
    jp dda_resume

fh_slab:
    ld a, (_DY+2)
    bit 7, a
    jr z, fh_slab_up
    ; looking down: slab top is half a block lower. Compare tmaxy < tmaxx+half
    ; and tmaxy < tmaxz+half instead (same thing, no negation).
    ld (fl_tx), hl
    ld (fl_tz), de
    ld hl, (_dda_deltay)
    HALF                    ; hl = deltay/2
    push hl
    pop bc                  ; bc = half
    ld hl, (fl_tx)
    add hl, bc              ; tmaxx + half
    ex de, hl               ; de = tmaxx+half, hl = tmaxz
    add hl, bc              ; tmaxz + half
    ex de, hl               ; hl = tmaxx+half, de = tmaxz+half
    lea bc, iy+0            ; bc = tmaxy
    call fl_ymin
    ld hl, (fl_tx)          ; ld leaves the carry flag alone
    ld de, (fl_tz)
    jp c, fl_draw
    jp fl_tex
fh_slab_up:
    ld a, (fl_axis)
    cp a, 1
    jp z, fl_draw
    ; falls into fl_tex

fl_tex:                     ; back to the textured path for this axis (hit_id already set)
    ld a, (fl_axis)
    or a, a
    jr z, fl_tex_x
    dec a
    jr z, fl_tex_y
    ld a, (hit_id)          ; txtmth?_b expect a = id
    jp txtmthz_b
fl_tex_x:
    ld a, (hit_id)
    jp txtmthx_b
fl_tex_y:
    ld a, (hit_id)
    jp txtmthy_b

; ids RBP1..FLOOREND1-1 (13 entries). KEEP IN SYNC with floorcolorsconst[] in main.cpp
public _floorcolors_tbl
_floorcolors_tbl:
    db 255, 96, 224, 30   ; snowcarpet, dustunlit, dustlit, waterfloor
    db 108, 238, 255, 0         ; unusedfloor1-4
    db 28                 ; waterslab
    db 0, 0, 0, 0         ; unusedslab1-4

fl_draw:                    ; draw floorcolors[id] as a 5x5 rect
    ld de, 0
    ld a, (hit_id)
    ld e, a
    ld hl, _floorcolors_tbl-RBP1
    add hl, de
    ld a, (hl)
    jp draw5x5

; fl_ymin: in hl = tmaxx, de = tmaxz, bc = tmaxy.
; out: carry set <=> tmaxy < tmaxx AND tmaxy < tmaxz. Preserves hl, bc, de.
fl_ymin:
    push hl
    or a, a
    sbc hl, bc              ; tmaxx - tmaxy
    jr z, fl_ymin_no
    jp m, fl_ymin_no
    push de
    ex de, hl
    or a, a
    sbc hl, bc              ; tmaxz - tmaxy
    pop de
    jr z, fl_ymin_no
    jp m, fl_ymin_no
    pop hl
    scf
    ret
fl_ymin_no:
    pop hl
    or a, a
    ret


; =====================================================================
; fracmul (routine form of FRACMUL, for C)
; =====================================================================
fracmul:
    FRACMUL
    ret

; int fracmul_c(int delta, uint8_t k16)
_fracmul_c:
    ld hl, 3
    add hl, sp              ; hl -> first arg (return address is at sp)
    ld de, (hl)             ; de = delta
    inc hl
    inc hl
    inc hl
    ld a, (hl)              ; a = k*16 (second arg, pushed as 3 bytes)
    ex de, hl               ; hl = delta
    jp fracmul              ; fracmul's ret returns to the C caller


; =====================================================================
; 7. COLUMN LOOPS
; =====================================================================
; All three: ix = rectaddr for the whole routine (stored back on exit),
; _dda_deltay (memory) set by C (patched into all 8 blocks by A and B; A2
; reuses the patch A made for the same row).

; ---- Pass A: 32 columns (x = 0,10,..,310), every column traced ----
_raycast_cols_A:
    push ix
    push iy
if DDA_SMC_Y
    call patch_y_all        ; once per row (clobbers a, bc, hl, iy)
end if
    ld ix, (rectaddr)
    ld a, 32
    ld (_col_cnt), a
colA:
    COLUMN_TRACE 30, qx_np, fx_k, qz_np, fz_k
    ld a, (_col_cnt)
    dec a
    ld (_col_cnt), a
    jp nz, colA
    ld (rectaddr), ix
    pop iy
    pop ix
    ret

; ---- Pass A2: 32 columns (x = 5,15,..,315); flat-fill if both neighbours match ----
_raycast_cols_A2:
    push ix
    push iy
    ld ix, (rectaddr)
    ld a, 32
    ld (_col_cnt), a
colA2:
    ld a, (_col_cnt)
    dec a
    jr z, colA2_trace           ; x=315 has no right neighbour: always trace
    ld a, (ix-1)                ; colour = pixel to the left
    cp a, (ix+6)                ; vs pixel to the right (res+1)
    jr nz, colA2_trace
    call draw5x5                ; a = colour, ix += 10
    ld hl, (_col_cx)
    ld bc, 30
    add hl, bc
    ld (_col_cx), hl
    ld hl, (_col_cz)
    add hl, bc
    ld (_col_cz), hl
    jp colA2_next
colA2_trace:
    COLUMN_TRACE 30, qxc_np, fxc_k, qzc_np, fzc_k
colA2_next:
    ld a, (_col_cnt)
    dec a
    ld (_col_cnt), a
    jp nz, colA2
    ld (rectaddr), ix
    pop iy
    pop ix
    ret

; ---- Pass B: 64 columns, 5 apart; flat-fill if cell above == cell below ----
; (compares TOP rows only: the other rows are stale until duplicate_rows runs)
_raycast_cols_B:
    push ix
    push iy
if DDA_SMC_Y
    call patch_y_all
end if
    ld ix, (rectaddr)
    ld a, 64
    ld (_col_cnt), a
colB:
    lea hl, ix+0
    ld bc, -1600                ; 5 rows up: top row of the cell above
    add hl, bc
    ld a, (hl)                  ; colour of the cell above
    ld bc, 3200                 ; -> ix + 1600: top row of the cell below
    add hl, bc
    cp a, (hl)
    jr nz, colB_trace
    call draw5x5_5              ; neighbours match: flat fill (a = colour), ix += 5
    ld hl, (_col_cx)
    ld bc, 15                   ; res flints * 3 bytes
    add hl, bc
    ld (_col_cx), hl
    ld hl, (_col_cz)
    add hl, bc
    ld (_col_cz), hl
    jp colB_next
colB_trace:
    COLUMN_TRACE 15, qxb_np, fxb_k, qzb_np, fzb_k
    lea ix, ix-5                ; pass B columns are 5 apart, not 10
colB_next:
    ld a, (_col_cnt)
    dec a
    ld (_col_cnt), a
    jp nz, colB
    ld (rectaddr), ix
    pop iy
    pop ix
    ret


; =====================================================================
; 8. C GLUE
; =====================================================================
; The DDA keeps its step counter in b', block pointer in hl', scratch in de'.
; Call these once per frame, inside di/ei.
_save_shadow_bc:
    exx
    ld (shadow_bc_save), bc
    ld (shadow_hl_save), hl
    ld (shadow_de_save), de
    exx
    ret
_restore_shadow_bc:
    exx
    ld bc, (shadow_bc_save)
    ld hl, (shadow_hl_save)
    ld de, (shadow_de_save)
    exx
    ret

; void init_cursor_dda(void): copy the (position-independent) quadrant loops
; into cursor RAM. Call after gfx_Begin(), and again after anything that
; resets the LCD (gc_after). Copies from dda_blk_start so the pad byte in
; front of dda_q0 comes along. Delta operands are copied as zeros; they are
; re-patched on the next row / call.
_init_cursor_dda:
if DDA_CURSOR
    ld hl, dda_blk_start
    ld de, 0E30800h + CUR_OFS
    ld bc, dda_blk_end - dda_blk_start
    ldir
    ld hl, DDA_ITERS
    ld (hl), 15;
end if
    ret

; ---- getters (so C can address asm-owned variables) ----
_getddadeltax:
    ld hl, _dda_deltax
    ret
_getddadeltay:
    ld hl, _dda_deltay
    ret
_getddadeltaz:
    ld hl, _dda_deltaz
    ret
_getddacurrblock:
    ld hl, _dda_currblock
    ret
_getddatmaxx:
    ld hl, _dda_tmaxx
    ret
_getddatmaxy:
    ld hl, _dda_tmaxy
    ret
_getddatmaxz:
    ld hl, _dda_tmaxz
    ret

public _inv_tabler
_inv_tabler:
repeat 1500
    nop
    nop
    nop
end repeat

public _duplicate_rows
_duplicate_rows:;first argument is bufferstart
	push ix
	ld ix, 0
	add ix, sp
	ld de, (ix+6)
	ld hl, 320
	add hl, de
	ex de, hl
	;hl is top row, de is row below it
	ld a, 35
	.loop:
		ld bc, 1280
		ldir
		ld bc, 320
		add hl, bc
		ex de, hl
		add hl, bc
		ex de, hl
		dec a
		jp nz, .loop
		
	
	pop ix
	ret