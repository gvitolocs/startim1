Disassembly of section .data:

c0275d24 <.data+0x26dd24>:
c0275d24:	e1a0c00d 	mov	ip, sp
c0275d28:	e92ddff0 	push	{r4, r5, r6, r7, r8, r9, sl, fp, ip, lr, pc}
c0275d2c:	e24cb004 	sub	fp, ip, #4
c0275d30:	e24dd01c 	sub	sp, sp, #28
c0275d34:	e5903004 	ldr	r3, [r0, #4]
c0275d38:	e1a05000 	mov	r5, r0
c0275d3c:	e59f7578 	ldr	r7, [pc, #1400]	@ 0xc02762bc
c0275d40:	e3530001 	cmp	r3, #1
c0275d44:	1a00009c 	bne	0xc0275fbc
c0275d48:	e590306c 	ldr	r3, [r0, #108]	@ 0x6c
c0275d4c:	e3a02000 	mov	r2, #0
c0275d50:	e5873188 	str	r3, [r7, #392]	@ 0x188
c0275d54:	e5903194 	ldr	r3, [r0, #404]	@ 0x194
c0275d58:	e8930003 	ldm	r3, {r0, r1}
c0275d5c:	e2811001 	add	r1, r1, #1
c0275d60:	e0601001 	rsb	r1, r0, r1
c0275d64:	ebf7493d 	bl	0xc0048260
c0275d68:	e59f3550 	ldr	r3, [pc, #1360]	@ 0xc02762c0
c0275d6c:	e59f1550 	ldr	r1, [pc, #1360]	@ 0xc02762c4
c0275d70:	e5933000 	ldr	r3, [r3]
c0275d74:	e3530006 	cmp	r3, #6
c0275d78:	e1a02000 	mov	r2, r0
c0275d7c:	e5810000 	str	r0, [r1]
c0275d80:	9a000003 	bls	0xc0275d94
c0275d84:	e5953194 	ldr	r3, [r5, #404]	@ 0x194
c0275d88:	e59f0538 	ldr	r0, [pc, #1336]	@ 0xc02762c8
c0275d8c:	e5931000 	ldr	r1, [r3]
c0275d90:	eb0a015b 	bl	0xc04f6304
c0275d94:	e59f3528 	ldr	r3, [pc, #1320]	@ 0xc02762c4
c0275d98:	e5933000 	ldr	r3, [r3]
c0275d9c:	e3530000 	cmp	r3, #0
c0275da0:	0a000141 	beq	0xc02762ac
c0275da4:	e59f3520 	ldr	r3, [pc, #1312]	@ 0xc02762cc
c0275da8:	e5933000 	ldr	r3, [r3]
c0275dac:	e3530006 	cmp	r3, #6
c0275db0:	da000011 	ble	0xc0275dfc
c0275db4:	e3a01c01 	mov	r1, #256	@ 0x100
c0275db8:	e3a02000 	mov	r2, #0
c0275dbc:	e3a00657 	mov	r0, #91226112	@ 0x5700000
c0275dc0:	ebf74926 	bl	0xc0048260
c0275dc4:	e59f34f4 	ldr	r3, [pc, #1268]	@ 0xc02762c0
c0275dc8:	e59f1500 	ldr	r1, [pc, #1280]	@ 0xc02762d0
c0275dcc:	e5933000 	ldr	r3, [r3]
c0275dd0:	e3530006 	cmp	r3, #6
c0275dd4:	e1a02000 	mov	r2, r0
c0275dd8:	e5810000 	str	r0, [r1]
c0275ddc:	9a000002 	bls	0xc0275dec
c0275de0:	e59f04ec 	ldr	r0, [pc, #1260]	@ 0xc02762d4
c0275de4:	e3a01657 	mov	r1, #91226112	@ 0x5700000
c0275de8:	eb0a0145 	bl	0xc04f6304
c0275dec:	e59f34dc 	ldr	r3, [pc, #1244]	@ 0xc02762d0
c0275df0:	e5933000 	ldr	r3, [r3]
c0275df4:	e3530000 	cmp	r3, #0
c0275df8:	0a00012b 	beq	0xc02762ac
c0275dfc:	e3a01000 	mov	r1, #0
c0275e00:	e1a00005 	mov	r0, r5
c0275e04:	eb00b7c7 	bl	0xc02a3d28
c0275e08:	e3a0c000 	mov	ip, #0
c0275e0c:	e1a0200c 	mov	r2, ip
c0275e10:	e58dc004 	str	ip, [sp, #4]
c0275e14:	e59f44a0 	ldr	r4, [pc, #1184]	@ 0xc02762bc
c0275e18:	e3a03020 	mov	r3, #32
c0275e1c:	e59fc4b4 	ldr	ip, [pc, #1204]	@ 0xc02762d8
c0275e20:	e59f14b4 	ldr	r1, [pc, #1204]	@ 0xc02762dc
c0275e24:	e58dc000 	str	ip, [sp]
c0275e28:	e584018c 	str	r0, [r4, #396]	@ 0x18c
c0275e2c:	ebf99f83 	bl	0xc00ddc40
c0275e30:	e2507000 	subs	r7, r0, #0
c0275e34:	0a000002 	beq	0xc0275e44
c0275e38:	e59f04a0 	ldr	r0, [pc, #1184]	@ 0xc02762e0
c0275e3c:	eb0a0130 	bl	0xc04f6304
c0275e40:	ea00011a 	b	0xc02762b0
c0275e44:	e594018c 	ldr	r0, [r4, #396]	@ 0x18c
c0275e48:	ebf9a0d1 	bl	0xc00de194
c0275e4c:	e59f3478 	ldr	r3, [pc, #1144]	@ 0xc02762cc
c0275e50:	e5933000 	ldr	r3, [r3]
c0275e54:	e3530008 	cmp	r3, #8
c0275e58:	1a000030 	bne	0xc0275f20
c0275e5c:	e5943188 	ldr	r3, [r4, #392]	@ 0x188
c0275e60:	e3530000 	cmp	r3, #0
c0275e64:	0a00002d 	beq	0xc0275f20
c0275e68:	e5933010 	ldr	r3, [r3, #16]
c0275e6c:	e3530001 	cmp	r3, #1
c0275e70:	1a00002a 	bne	0xc0275f20
c0275e74:	e3a01c01 	mov	r1, #256	@ 0x100
c0275e78:	e59f0464 	ldr	r0, [pc, #1124]	@ 0xc02762e4
c0275e7c:	e1a02007 	mov	r2, r7
c0275e80:	ebf748f6 	bl	0xc0048260
c0275e84:	e59f345c 	ldr	r3, [pc, #1116]	@ 0xc02762e8
c0275e88:	e3500000 	cmp	r0, #0
c0275e8c:	e1a01000 	mov	r1, r0
c0275e90:	e5830000 	str	r0, [r3]
c0275e94:	0a00001a 	beq	0xc0275f04
c0275e98:	e59f344c 	ldr	r3, [pc, #1100]	@ 0xc02762ec
c0275e9c:	e5d33014 	ldrb	r3, [r3, #20]
c0275ea0:	e3530000 	cmp	r3, #0
c0275ea4:	0a000001 	beq	0xc0275eb0
c0275ea8:	e59f0440 	ldr	r0, [pc, #1088]	@ 0xc02762f0
c0275eac:	eb0a0114 	bl	0xc04f6304
c0275eb0:	f57ff04f 	dsb	sy
c0275eb4:	e59f3438 	ldr	r3, [pc, #1080]	@ 0xc02762f4
c0275eb8:	e5933018 	ldr	r3, [r3, #24]
c0275ebc:	e3530000 	cmp	r3, #0
c0275ec0:	0a000000 	beq	0xc0275ec8
c0275ec4:	e12fff33 	blx	r3
c0275ec8:	e59f3418 	ldr	r3, [pc, #1048]	@ 0xc02762e8
c0275ecc:	e3a02004 	mov	r2, #4
c0275ed0:	e5933000 	ldr	r3, [r3]
c0275ed4:	e5832028 	str	r2, [r3, #40]	@ 0x28
c0275ed8:	f57ff04f 	dsb	sy
c0275edc:	e59f3410 	ldr	r3, [pc, #1040]	@ 0xc02762f4
c0275ee0:	e5933018 	ldr	r3, [r3, #24]
c0275ee4:	e3530000 	cmp	r3, #0
c0275ee8:	0a000000 	beq	0xc0275ef0
c0275eec:	e12fff33 	blx	r3
c0275ef0:	e59f33f0 	ldr	r3, [pc, #1008]	@ 0xc02762e8
c0275ef4:	e3a0200c 	mov	r2, #12
c0275ef8:	e5933000 	ldr	r3, [r3]
c0275efc:	e5832028 	str	r2, [r3, #40]	@ 0x28
c0275f00:	ea000006 	b	0xc0275f20
c0275f04:	e59f03ec 	ldr	r0, [pc, #1004]	@ 0xc02762f8
c0275f08:	eb0a00fd 	bl	0xc04f6304
c0275f0c:	e1a01007 	mov	r1, r7
c0275f10:	e594018c 	ldr	r0, [r4, #396]	@ 0x18c
c0275f14:	e3e0700b 	mvn	r7, #11
c0275f18:	ebf9a07f 	bl	0xc00de11c
c0275f1c:	ea0000e3 	b	0xc02762b0
c0275f20:	e59f3394 	ldr	r3, [pc, #916]	@ 0xc02762bc
c0275f24:	e5933188 	ldr	r3, [r3, #392]	@ 0x188
c0275f28:	e3530000 	cmp	r3, #0
c0275f2c:	0a00001e 	beq	0xc0275fac
c0275f30:	e5932000 	ldr	r2, [r3]
c0275f34:	e59f33b0 	ldr	r3, [pc, #944]	@ 0xc02762ec
c0275f38:	e5d3302c 	ldrb	r3, [r3, #44]	@ 0x2c
c0275f3c:	e3530000 	cmp	r3, #0
c0275f40:	e59f33b4 	ldr	r3, [pc, #948]	@ 0xc02762fc
c0275f44:	e583204c 	str	r2, [r3, #76]	@ 0x4c
c0275f48:	0a000002 	beq	0xc0275f58
c0275f4c:	e59f03ac 	ldr	r0, [pc, #940]	@ 0xc0276300
c0275f50:	e59f13ac 	ldr	r1, [pc, #940]	@ 0xc0276304
c0275f54:	eb0a00ea 	bl	0xc04f6304
c0275f58:	e59f336c 	ldr	r3, [pc, #876]	@ 0xc02762cc
c0275f5c:	e5933000 	ldr	r3, [r3]
c0275f60:	e3530004 	cmp	r3, #4
c0275f64:	1a000010 	bne	0xc0275fac
c0275f68:	e59f334c 	ldr	r3, [pc, #844]	@ 0xc02762bc
c0275f6c:	e5933188 	ldr	r3, [r3, #392]	@ 0x188
c0275f70:	e5933008 	ldr	r3, [r3, #8]
c0275f74:	e3530000 	cmp	r3, #0
c0275f78:	0a00000b 	beq	0xc0275fac
c0275f7c:	e12fff33 	blx	r3
c0275f80:	e3500000 	cmp	r0, #0
c0275f84:	159f1378 	ldrne	r1, [pc, #888]	@ 0xc0276304
c0275f88:	159f0378 	ldrne	r0, [pc, #888]	@ 0xc0276308
c0275f8c:	1a000005 	bne	0xc0275fa8
c0275f90:	e59f3354 	ldr	r3, [pc, #852]	@ 0xc02762ec
c0275f94:	e5d33044 	ldrb	r3, [r3, #68]	@ 0x44
c0275f98:	e3530000 	cmp	r3, #0
c0275f9c:	0a000002 	beq	0xc0275fac
c0275fa0:	e59f0364 	ldr	r0, [pc, #868]	@ 0xc027630c
c0275fa4:	e59f1358 	ldr	r1, [pc, #856]	@ 0xc0276304
c0275fa8:	eb0a00d5 	bl	0xc04f6304
c0275fac:	e59f3308 	ldr	r3, [pc, #776]	@ 0xc02762bc
c0275fb0:	e3a02001 	mov	r2, #1
c0275fb4:	e5832190 	str	r2, [r3, #400]	@ 0x190
c0275fb8:	ea0000bc 	b	0xc02762b0
c0275fbc:	e2804008 	add	r4, r0, #8
c0275fc0:	e1a00004 	mov	r0, r4
c0275fc4:	ebfffe47 	bl	0xc02758e8
c0275fc8:	e5973190 	ldr	r3, [r7, #400]	@ 0x190
c0275fcc:	e3530000 	cmp	r3, #0
c0275fd0:	03e07000 	mvneq	r7, #0
c0275fd4:	0a0000b5 	beq	0xc02762b0
c0275fd8:	e1a00004 	mov	r0, r4
c0275fdc:	eb00b1bd 	bl	0xc02a26d8
c0275fe0:	e2504000 	subs	r4, r0, #0
c0275fe4:	03e07012 	mvneq	r7, #18
c0275fe8:	0a0000b0 	beq	0xc02762b0
c0275fec:	e5942000 	ldr	r2, [r4]
c0275ff0:	e59f3318 	ldr	r3, [pc, #792]	@ 0xc0276310
c0275ff4:	e1520003 	cmp	r2, r3
c0275ff8:	13e07015 	mvnne	r7, #21
c0275ffc:	1a0000ab 	bne	0xc02762b0
c0276000:	e5973194 	ldr	r3, [r7, #404]	@ 0x194
c0276004:	e353001f 	cmp	r3, #31
c0276008:	ca0000a7 	bgt	0xc02762ac
c027600c:	e59f0300 	ldr	r0, [pc, #768]	@ 0xc0276314
c0276010:	e5951004 	ldr	r1, [r5, #4]
c0276014:	eb00b960 	bl	0xc02a459c
c0276018:	e2506000 	subs	r6, r0, #0
c027601c:	0a0000a2 	beq	0xc02762ac
c0276020:	e58462f4 	str	r6, [r4, #756]	@ 0x2f4
