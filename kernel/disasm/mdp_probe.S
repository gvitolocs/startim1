Disassembly of section .data:

c025fa14 <.data+0x257a14>:
c025fa14:	e1a0c00d 	mov	ip, sp
c025fa18:	e92dd9f0 	push	{r4, r5, r6, r7, r8, fp, ip, lr, pc}
c025fa1c:	e24cb004 	sub	fp, ip, #4
c025fa20:	e24dd00c 	sub	sp, sp, #12
c025fa24:	e5902004 	ldr	r2, [r0, #4]
c025fa28:	e1a05000 	mov	r5, r0
c025fa2c:	e3520000 	cmp	r2, #0
c025fa30:	1a000078 	bne	0xc025fc18
c025fa34:	e5903190 	ldr	r3, [r0, #400]	@ 0x190
c025fa38:	e3530000 	cmp	r3, #0
c025fa3c:	0a000075 	beq	0xc025fc18
c025fa40:	e590106c 	ldr	r1, [r0, #108]	@ 0x6c
c025fa44:	e59f3508 	ldr	r3, [pc, #1288]	@ 0xc025ff54
c025fa48:	e58312d0 	str	r1, [r3, #720]	@ 0x2d0
c025fa4c:	e5903194 	ldr	r3, [r0, #404]	@ 0x194
c025fa50:	e8930003 	ldm	r3, {r0, r1}
c025fa54:	e2811001 	add	r1, r1, #1
c025fa58:	e0601001 	rsb	r1, r0, r1
c025fa5c:	ebf7a1ff 	bl	0xc0048260
c025fa60:	e59f34f0 	ldr	r3, [pc, #1264]	@ 0xc025ff58
c025fa64:	e59f14f0 	ldr	r1, [pc, #1264]	@ 0xc025ff5c
c025fa68:	e5933000 	ldr	r3, [r3]
c025fa6c:	e3530007 	cmp	r3, #7
c025fa70:	e1a02000 	mov	r2, r0
c025fa74:	e5810000 	str	r0, [r1]
c025fa78:	9a000003 	bls	0xc025fa8c
c025fa7c:	e5953194 	ldr	r3, [r5, #404]	@ 0x194
c025fa80:	e59f04d8 	ldr	r0, [pc, #1240]	@ 0xc025ff60
c025fa84:	e5931000 	ldr	r1, [r3]
c025fa88:	eb0a5a1d 	bl	0xc04f6304
c025fa8c:	e59f34c8 	ldr	r3, [pc, #1224]	@ 0xc025ff5c
c025fa90:	e5933000 	ldr	r3, [r3]
c025fa94:	e3530000 	cmp	r3, #0
c025fa98:	0a000129 	beq	0xc025ff44
c025fa9c:	e1a00005 	mov	r0, r5
c025faa0:	e3a01000 	mov	r1, #0
c025faa4:	eb01109f 	bl	0xc02a3d28
c025faa8:	e59f44a4 	ldr	r4, [pc, #1188]	@ 0xc025ff54
c025faac:	e59f54b0 	ldr	r5, [pc, #1200]	@ 0xc025ff64
c025fab0:	e3a0c000 	mov	ip, #0
c025fab4:	e1a0200c 	mov	r2, ip
c025fab8:	e59f14a8 	ldr	r1, [pc, #1192]	@ 0xc025ff68
c025fabc:	e594e2d0 	ldr	lr, [r4, #720]	@ 0x2d0
c025fac0:	e3a03020 	mov	r3, #32
c025fac4:	e58402e0 	str	r0, [r4, #736]	@ 0x2e0
c025fac8:	e59ee02c 	ldr	lr, [lr, #44]	@ 0x2c
c025facc:	e88d1020 	stm	sp, {r5, ip}
c025fad0:	e584e2e4 	str	lr, [r4, #740]	@ 0x2e4
c025fad4:	ebf9f859 	bl	0xc00ddc40
c025fad8:	e2508000 	subs	r8, r0, #0
c025fadc:	0a000002 	beq	0xc025faec
c025fae0:	e59f0484 	ldr	r0, [pc, #1156]	@ 0xc025ff6c
c025fae4:	eb0a5a06 	bl	0xc04f6304
c025fae8:	ea000116 	b	0xc025ff48
c025faec:	e59402e0 	ldr	r0, [r4, #736]	@ 0x2e0
c025faf0:	ebf9f9a7 	bl	0xc00de194
c025faf4:	e1a00008 	mov	r0, r8
c025faf8:	e59f1470 	ldr	r1, [pc, #1136]	@ 0xc025ff70
c025fafc:	eb00709a 	bl	0xc027bd6c
c025fb00:	e3700a01 	cmn	r0, #4096	@ 0x1000
c025fb04:	e58402cc 	str	r0, [r4, #716]	@ 0x2cc
c025fb08:	858482cc 	strhi	r8, [r4, #716]	@ 0x2cc
c025fb0c:	8a000000 	bhi	0xc025fb14
c025fb10:	eb006ebb 	bl	0xc027b604
c025fb14:	e3a00000 	mov	r0, #0
c025fb18:	e59f1454 	ldr	r1, [pc, #1108]	@ 0xc025ff74
c025fb1c:	eb04c3bb 	bl	0xc0390a10
c025fb20:	e59f442c 	ldr	r4, [pc, #1068]	@ 0xc025ff54
c025fb24:	e3700a01 	cmn	r0, #4096	@ 0x1000
c025fb28:	e58402e8 	str	r0, [r4, #744]	@ 0x2e8
c025fb2c:	9a000004 	bls	0xc025fb44
c025fb30:	e1a05000 	mov	r5, r0
c025fb34:	e59f043c 	ldr	r0, [pc, #1084]	@ 0xc025ff78
c025fb38:	e1a01005 	mov	r1, r5
c025fb3c:	eb0a59f0 	bl	0xc04f6304
c025fb40:	ea000028 	b	0xc025fbe8
c025fb44:	e3a00000 	mov	r0, #0
c025fb48:	e59f142c 	ldr	r1, [pc, #1068]	@ 0xc025ff7c
c025fb4c:	eb04c3af 	bl	0xc0390a10
c025fb50:	e3700a01 	cmn	r0, #4096	@ 0x1000
c025fb54:	e58402ec 	str	r0, [r4, #748]	@ 0x2ec
c025fb58:	83a03000 	movhi	r3, #0
c025fb5c:	858432ec 	strhi	r3, [r4, #748]	@ 0x2ec
c025fb60:	e59f43ec 	ldr	r4, [pc, #1004]	@ 0xc025ff54
c025fb64:	e59432e4 	ldr	r3, [r4, #740]	@ 0x2e4
c025fb68:	e3530008 	cmp	r3, #8
c025fb6c:	13a03000 	movne	r3, #0
c025fb70:	158432f4 	strne	r3, [r4, #756]	@ 0x2f4
c025fb74:	158432f0 	strne	r3, [r4, #752]	@ 0x2f0
c025fb78:	1a000020 	bne	0xc025fc00
c025fb7c:	e3a00000 	mov	r0, #0
c025fb80:	e59f13f8 	ldr	r1, [pc, #1016]	@ 0xc025ff80
c025fb84:	eb04c3a1 	bl	0xc0390a10
c025fb88:	e3700a01 	cmn	r0, #4096	@ 0x1000
c025fb8c:	e58402f0 	str	r0, [r4, #752]	@ 0x2f0
c025fb90:	9a000006 	bls	0xc025fbb0
c025fb94:	e1a05000 	mov	r5, r0
c025fb98:	e59402e8 	ldr	r0, [r4, #744]	@ 0x2e8
c025fb9c:	eb04c337 	bl	0xc0390880
c025fba0:	e1a01005 	mov	r1, r5
c025fba4:	e59f03d8 	ldr	r0, [pc, #984]	@ 0xc025ff84
c025fba8:	eb0a59d5 	bl	0xc04f6304
c025fbac:	ea000010 	b	0xc025fbf4
c025fbb0:	e3a00000 	mov	r0, #0
c025fbb4:	e59f13cc 	ldr	r1, [pc, #972]	@ 0xc025ff88
c025fbb8:	eb04c394 	bl	0xc0390a10
c025fbbc:	e3700a01 	cmn	r0, #4096	@ 0x1000
c025fbc0:	e58402f4 	str	r0, [r4, #756]	@ 0x2f4
c025fbc4:	9a00000d 	bls	0xc025fc00
c025fbc8:	e1a05000 	mov	r5, r0
c025fbcc:	e59f03a4 	ldr	r0, [pc, #932]	@ 0xc025ff78
c025fbd0:	e1a01005 	mov	r1, r5
c025fbd4:	eb0a59ca 	bl	0xc04f6304
c025fbd8:	e59402e8 	ldr	r0, [r4, #744]	@ 0x2e8
c025fbdc:	eb04c327 	bl	0xc0390880
c025fbe0:	e59402f0 	ldr	r0, [r4, #752]	@ 0x2f0
c025fbe4:	eb04c325 	bl	0xc0390880
c025fbe8:	e59402e0 	ldr	r0, [r4, #736]	@ 0x2e0
c025fbec:	e3a01000 	mov	r1, #0
c025fbf0:	ebf9f949 	bl	0xc00de11c
c025fbf4:	e3550000 	cmp	r5, #0
c025fbf8:	11a08005 	movne	r8, r5
c025fbfc:	1a0000d1 	bne	0xc025ff48
c025fc00:	ebffff3a 	bl	0xc025f8f0
c025fc04:	eb000b04 	bl	0xc026281c
c025fc08:	e59f3344 	ldr	r3, [pc, #836]	@ 0xc025ff54
c025fc0c:	e3a02001 	mov	r2, #1
c025fc10:	e58322f8 	str	r2, [r3, #760]	@ 0x2f8
c025fc14:	ea0000cb 	b	0xc025ff48
c025fc18:	e59f6334 	ldr	r6, [pc, #820]	@ 0xc025ff54
c025fc1c:	e59632f8 	ldr	r3, [r6, #760]	@ 0x2f8
c025fc20:	e3530000 	cmp	r3, #0
c025fc24:	03e08000 	mvneq	r8, #0
c025fc28:	0a0000c6 	beq	0xc025ff48
c025fc2c:	e2857008 	add	r7, r5, #8
c025fc30:	e1a00007 	mov	r0, r7
c025fc34:	eb010aa7 	bl	0xc02a26d8
c025fc38:	e2504000 	subs	r4, r0, #0
c025fc3c:	03e08012 	mvneq	r8, #18
c025fc40:	0a0000c0 	beq	0xc025ff48
c025fc44:	e5942000 	ldr	r2, [r4]
c025fc48:	e59f333c 	ldr	r3, [pc, #828]	@ 0xc025ff8c
c025fc4c:	e1520003 	cmp	r2, r3
c025fc50:	13e08015 	mvnne	r8, #21
c025fc54:	1a0000bb 	bne	0xc025ff48
c025fc58:	e59632fc 	ldr	r3, [r6, #764]	@ 0x2fc
c025fc5c:	e353001f 	cmp	r3, #31
c025fc60:	ca0000b7 	bgt	0xc025ff44
c025fc64:	e59f0324 	ldr	r0, [pc, #804]	@ 0xc025ff90
c025fc68:	e5951004 	ldr	r1, [r5, #4]
c025fc6c:	eb01124a 	bl	0xc02a459c
c025fc70:	e2506000 	subs	r6, r0, #0
c025fc74:	0a0000b2 	beq	0xc025ff44
c025fc78:	e58462f4 	str	r6, [r4, #756]	@ 0x2f4
c025fc7c:	e3a020dc 	mov	r2, #220	@ 0xdc
c025fc80:	e595106c 	ldr	r1, [r5, #108]	@ 0x6c
c025fc84:	eb011221 	bl	0xc02a4510
c025fc88:	e3500000 	cmp	r0, #0
c025fc8c:	13e0800b 	mvnne	r8, #11
c025fc90:	159f02fc 	ldrne	r0, [pc, #764]	@ 0xc025ff94
c025fc94:	1a000052 	bne	0xc025fde4
c025fc98:	e596306c 	ldr	r3, [r6, #108]	@ 0x6c
c025fc9c:	e59f22f4 	ldr	r2, [pc, #756]	@ 0xc025ff98
c025fca0:	e58350d4 	str	r5, [r3, #212]	@ 0xd4
c025fca4:	e58320cc 	str	r2, [r3, #204]	@ 0xcc
c025fca8:	e59f22ec 	ldr	r2, [pc, #748]	@ 0xc025ff9c
c025fcac:	e58320d0 	str	r2, [r3, #208]	@ 0xd0
c025fcb0:	e59f22e8 	ldr	r2, [pc, #744]	@ 0xc025ffa0
c025fcb4:	e1d411b2 	ldrh	r1, [r4, #18]
c025fcb8:	e582105c 	str	r1, [r2, #92]	@ 0x5c
c025fcbc:	e1d421b2 	ldrh	r2, [r4, #18]
c025fcc0:	e2422001 	sub	r2, r2, #1
c025fcc4:	e3520008 	cmp	r2, #8
c025fcc8:	979ff102 	ldrls	pc, [pc, r2, lsl #2]
c025fccc:	ea000083 	b	0xc025fee0
c025fcd0:	c025fcf4 	strdgt	pc, [r5], -r4	@ <UNPREDICTABLE>
c025fcd4:	c025fcf4 	strdgt	pc, [r5], -r4	@ <UNPREDICTABLE>
c025fcd8:	c025fe1c 	eorgt	pc, r5, ip, lsl lr	@ <UNPREDICTABLE>
c025fcdc:	c025fcf4 	strdgt	pc, [r5], -r4	@ <UNPREDICTABLE>
c025fce0:	c025feb4 	strhtgt	pc, [r5], -r4	@ <UNPREDICTABLE>
c025fce4:	c025fe1c 	eorgt	pc, r5, ip, lsl lr	@ <UNPREDICTABLE>
c025fce8:	c025fee0 	eorgt	pc, r5, r0, ror #29
c025fcec:	c025fda4 	eorgt	pc, r5, r4, lsr #27
c025fcf0:	c025fdec 	eorgt	pc, r5, ip, ror #27
c025fcf4:	e1d431b2 	ldrh	r3, [r4, #18]
c025fcf8:	e3a01c02 	mov	r1, #512	@ 0x200
c025fcfc:	e59f02a0 	ldr	r0, [pc, #672]	@ 0xc025ffa4
c025fd00:	e2842f8e 	add	r2, r4, #568	@ 0x238
c025fd04:	e3530004 	cmp	r3, #4
c025fd08:	e2843fa7 	add	r3, r4, #668	@ 0x29c
c025fd0c:	e58432a0 	str	r3, [r4, #672]	@ 0x2a0
c025fd10:	e584329c 	str	r3, [r4, #668]	@ 0x29c
