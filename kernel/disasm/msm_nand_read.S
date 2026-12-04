Disassembly of section .data:

c02c57e8 <.data+0x2bd7e8>:
c02c57e8:	e1a0c00d 	mov	ip, sp
c02c57ec:	e92ddff0 	push	{r4, r5, r6, r7, r8, r9, sl, fp, ip, lr, pc}
c02c57f0:	e24cb004 	sub	fp, ip, #4
c02c57f4:	e24dd034 	sub	sp, sp, #52	@ 0x34
c02c57f8:	e1a05000 	mov	r5, r0
c02c57fc:	e590000c 	ldr	r0, [r0, #12]
c02c5800:	e59b4004 	ldr	r4, [fp, #4]
c02c5804:	e1530000 	cmp	r3, r0
c02c5808:	e59b8008 	ldr	r8, [fp, #8]
c02c580c:	e5959014 	ldr	r9, [r5, #20]
c02c5810:	e5951008 	ldr	r1, [r5, #8]
c02c5814:	8a000002 	bhi	0xc02c5824
c02c5818:	1a000003 	bne	0xc02c582c
c02c581c:	e1520001 	cmp	r2, r1
c02c5820:	9a000001 	bls	0xc02c582c
c02c5824:	e3e09015 	mvn	r9, #21
c02c5828:	ea000067 	b	0xc02c59cc
c02c582c:	e0926004 	adds	r6, r2, r4
c02c5830:	e2a37000 	adc	r7, r3, #0
c02c5834:	e1570000 	cmp	r7, r0
c02c5838:	8a000002 	bhi	0xc02c5848
c02c583c:	1a000002 	bne	0xc02c584c
c02c5840:	e1560001 	cmp	r6, r1
c02c5844:	9a000000 	bls	0xc02c584c
c02c5848:	e0624001 	rsb	r4, r2, r1
c02c584c:	e249a001 	sub	sl, r9, #1
c02c5850:	e1a07002 	mov	r7, r2
c02c5854:	e012a00a 	ands	sl, r2, sl
c02c5858:	1a000005 	bne	0xc02c5874
c02c585c:	e1a00004 	mov	r0, r4
c02c5860:	e1a01009 	mov	r1, r9
c02c5864:	ebfdde5c 	bl	0xc023d1dc
c02c5868:	e3510000 	cmp	r1, #0
c02c586c:	01a0600a 	moveq	r6, sl
c02c5870:	0a000009 	beq	0xc02c589c
c02c5874:	e1a00009 	mov	r0, r9
c02c5878:	e3a010d0 	mov	r1, #208	@ 0xd0
c02c587c:	ebf943f0 	bl	0xc0116844
c02c5880:	e2506000 	subs	r6, r0, #0
c02c5884:	1a000004 	bne	0xc02c589c
c02c5888:	e59f1148 	ldr	r1, [pc, #328]	@ 0xc02c59d8
c02c588c:	e3e0900b 	mvn	r9, #11
c02c5890:	e59f0144 	ldr	r0, [pc, #324]	@ 0xc02c59dc
c02c5894:	eb08c29a 	bl	0xc04f6304
c02c5898:	ea00004b 	b	0xc02c59cc
c02c589c:	e3580000 	cmp	r8, #0
c02c58a0:	e2699000 	rsb	r9, r9, #0
c02c58a4:	e0079009 	and	r9, r7, r9
c02c58a8:	13a03000 	movne	r3, #0
c02c58ac:	e1a07006 	mov	r7, r6
c02c58b0:	15883000 	strne	r3, [r8]
c02c58b4:	e50b9050 	str	r9, [fp, #-80]	@ 0xffffffb0
c02c58b8:	e59b900c 	ldr	r9, [fp, #12]
c02c58bc:	ea000039 	b	0xc02c59a8
c02c58c0:	e5956014 	ldr	r6, [r5, #20]
c02c58c4:	e08a3004 	add	r3, sl, r4
c02c58c8:	e59fc110 	ldr	ip, [pc, #272]	@ 0xc02c59e0
c02c58cc:	e51b0050 	ldr	r0, [fp, #-80]	@ 0xffffffb0
c02c58d0:	e1530006 	cmp	r3, r6
c02c58d4:	e5951014 	ldr	r1, [r5, #20]
c02c58d8:	806a6006 	rsbhi	r6, sl, r6
c02c58dc:	91a06004 	movls	r6, r4
c02c58e0:	e1a02000 	mov	r2, r0
c02c58e4:	e1a03fc2 	asr	r3, r2, #31
c02c58e8:	e59c0034 	ldr	r0, [ip, #52]	@ 0x34
c02c58ec:	e1560001 	cmp	r6, r1
c02c58f0:	31a0c007 	movcc	ip, r7
c02c58f4:	21a0c009 	movcs	ip, r9
c02c58f8:	e3500000 	cmp	r0, #0
c02c58fc:	e50bc034 	str	ip, [fp, #-52]	@ 0xffffffcc
c02c5900:	e3a00000 	mov	r0, #0
c02c5904:	e50b1048 	str	r1, [fp, #-72]	@ 0xffffffb8
c02c5908:	e50b004c 	str	r0, [fp, #-76]	@ 0xffffffb4
c02c590c:	e50b0044 	str	r0, [fp, #-68]	@ 0xffffffbc
c02c5910:	e50b0040 	str	r0, [fp, #-64]	@ 0xffffffc0
c02c5914:	e50b0030 	str	r0, [fp, #-48]	@ 0xffffffd0
c02c5918:	1a000004 	bne	0xc02c5930
c02c591c:	e1a00005 	mov	r0, r5
c02c5920:	e24b104c 	sub	r1, fp, #76	@ 0x4c
c02c5924:	e58d1000 	str	r1, [sp]
c02c5928:	ebfffcd0 	bl	0xc02c4c70
c02c592c:	ea000003 	b	0xc02c5940
c02c5930:	e1a00005 	mov	r0, r5
c02c5934:	e24bc04c 	sub	ip, fp, #76	@ 0x4c
c02c5938:	e58dc000 	str	ip, [sp]
c02c593c:	ebfff7b7 	bl	0xc02c3820
c02c5940:	e3500000 	cmp	r0, #0
c02c5944:	0a000005 	beq	0xc02c5960
c02c5948:	e3570000 	cmp	r7, #0
c02c594c:	e1a09000 	mov	r9, r0
c02c5950:	e1a06007 	mov	r6, r7
c02c5954:	11a00007 	movne	r0, r7
c02c5958:	1a00001a 	bne	0xc02c59c8
c02c595c:	ea00001a 	b	0xc02c59cc
c02c5960:	e3580000 	cmp	r8, #0
c02c5964:	15983000 	ldrne	r3, [r8]
c02c5968:	10833006 	addne	r3, r3, r6
c02c596c:	15883000 	strne	r3, [r8]
c02c5970:	e5953014 	ldr	r3, [r5, #20]
c02c5974:	e1560003 	cmp	r6, r3
c02c5978:	2a000003 	bcs	0xc02c598c
c02c597c:	e087100a 	add	r1, r7, sl
c02c5980:	e1a00009 	mov	r0, r9
c02c5984:	e1a02006 	mov	r2, r6
c02c5988:	ebfdde34 	bl	0xc023d260
c02c598c:	e5953014 	ldr	r3, [r5, #20]
c02c5990:	e0899006 	add	r9, r9, r6
c02c5994:	e51b0050 	ldr	r0, [fp, #-80]	@ 0xffffffb0
c02c5998:	e0664004 	rsb	r4, r6, r4
c02c599c:	e3a0a000 	mov	sl, #0
c02c59a0:	e0800003 	add	r0, r0, r3
c02c59a4:	e50b0050 	str	r0, [fp, #-80]	@ 0xffffffb0
c02c59a8:	e3540000 	cmp	r4, #0
c02c59ac:	1affffc3 	bne	0xc02c58c0
c02c59b0:	e3570000 	cmp	r7, #0
c02c59b4:	e1a06007 	mov	r6, r7
c02c59b8:	01a09007 	moveq	r9, r7
c02c59bc:	0a000002 	beq	0xc02c59cc
c02c59c0:	e1a00007 	mov	r0, r7
c02c59c4:	e1a09004 	mov	r9, r4
c02c59c8:	ebf94087 	bl	0xc0115bec
c02c59cc:	e1a00009 	mov	r0, r9
c02c59d0:	e24bd028 	sub	sp, fp, #40	@ 0x28
c02c59d4:	e89daff0 	ldm	sp, {r4, r5, r6, r7, r8, r9, sl, fp, sp, pc}
c02c59d8:	c05623d8 	ldrsbgt	r2, [r6], #-56	@ 0xffffffc8
c02c59dc:	c065be0f 	rsbgt	fp, r5, pc, lsl #28
c02c59e0:	c0864d6c 	addgt	r4, r6, ip, ror #26
c02c59e4:	e1a0c00d 	mov	ip, sp
c02c59e8:	e92ddff0 	push	{r4, r5, r6, r7, r8, r9, sl, fp, ip, lr, pc}
c02c59ec:	e24cb004 	sub	fp, ip, #4
c02c59f0:	e24dd02c 	sub	sp, sp, #44	@ 0x2c
c02c59f4:	e1a09003 	mov	r9, r3
c02c59f8:	e590300c 	ldr	r3, [r0, #12]
c02c59fc:	e1a05000 	mov	r5, r0
c02c5a00:	e1a08002 	mov	r8, r2
c02c5a04:	e1530009 	cmp	r3, r9
c02c5a08:	3a000009 	bcc	0xc02c5a34
c02c5a0c:	1a000002 	bne	0xc02c5a1c
c02c5a10:	e5903008 	ldr	r3, [r0, #8]
c02c5a14:	e1530002 	cmp	r3, r2
c02c5a18:	3a000005 	bcc	0xc02c5a34
c02c5a1c:	e5951010 	ldr	r1, [r5, #16]
c02c5a20:	e3a03000 	mov	r3, #0
c02c5a24:	e2411001 	sub	r1, r1, #1
c02c5a28:	e0082001 	and	r2, r8, r1
c02c5a2c:	e192a003 	orrs	sl, r2, r3
c02c5a30:	0a000005 	beq	0xc02c5a4c
c02c5a34:	e1a02008 	mov	r2, r8
c02c5a38:	e59f1140 	ldr	r1, [pc, #320]	@ 0xc02c5b80
c02c5a3c:	e59f0140 	ldr	r0, [pc, #320]	@ 0xc02c5b84
c02c5a40:	e3e04015 	mvn	r4, #21
c02c5a44:	eb08c22e 	bl	0xc04f6304
c02c5a48:	ea000049 	b	0xc02c5b74
c02c5a4c:	e59f3134 	ldr	r3, [pc, #308]	@ 0xc02c5b88
c02c5a50:	e3a010d1 	mov	r1, #209	@ 0xd1
c02c5a54:	e593004c 	ldr	r0, [r3, #76]	@ 0x4c
c02c5a58:	ebf943b8 	bl	0xc0116940
c02c5a5c:	e2507000 	subs	r7, r0, #0
c02c5a60:	1a000004 	bne	0xc02c5a78
c02c5a64:	e59f1114 	ldr	r1, [pc, #276]	@ 0xc02c5b80
c02c5a68:	e3e0400b 	mvn	r4, #11
c02c5a6c:	e59f0118 	ldr	r0, [pc, #280]	@ 0xc02c5b8c
c02c5a70:	eb08c223 	bl	0xc04f6304
c02c5a74:	ea00003e 	b	0xc02c5b74
c02c5a78:	e1a0600a 	mov	r6, sl
c02c5a7c:	e2874b02 	add	r4, r7, #2048	@ 0x800
c02c5a80:	e3a01d21 	mov	r1, #2112	@ 0x840
c02c5a84:	ebfddfcd 	bl	0xc023d9c0
c02c5a88:	e3a03002 	mov	r3, #2
c02c5a8c:	e50ba044 	str	sl, [fp, #-68]	@ 0xffffffbc
c02c5a90:	e50b304c 	str	r3, [fp, #-76]	@ 0xffffffb4
c02c5a94:	e3a03d21 	mov	r3, #2112	@ 0x840
c02c5a98:	e50ba040 	str	sl, [fp, #-64]	@ 0xffffffc0
c02c5a9c:	e50b3048 	str	r3, [fp, #-72]	@ 0xffffffb8
c02c5aa0:	e50ba03c 	str	sl, [fp, #-60]	@ 0xffffffc4
c02c5aa4:	e50ba038 	str	sl, [fp, #-56]	@ 0xffffffc8
c02c5aa8:	e50b7034 	str	r7, [fp, #-52]	@ 0xffffffcc
c02c5aac:	e50ba030 	str	sl, [fp, #-48]	@ 0xffffffd0
c02c5ab0:	e5953014 	ldr	r3, [r5, #20]
c02c5ab4:	e24b204c 	sub	r2, fp, #76	@ 0x4c
c02c5ab8:	e1a00005 	mov	r0, r5
c02c5abc:	e58d2000 	str	r2, [sp]
c02c5ac0:	e0030693 	mul	r3, r3, r6
c02c5ac4:	e2866001 	add	r6, r6, #1
c02c5ac8:	e0988003 	adds	r8, r8, r3
c02c5acc:	e2a99000 	adc	r9, r9, #0
c02c5ad0:	e1a02008 	mov	r2, r8
c02c5ad4:	e1a03009 	mov	r3, r9
c02c5ad8:	ebfff2c2 	bl	0xc02c25e8
c02c5adc:	e2503000 	subs	r3, r0, #0
c02c5ae0:	0a000004 	beq	0xc02c5af8
c02c5ae4:	e59f1094 	ldr	r1, [pc, #148]	@ 0xc02c5b80
