Disassembly of section .data:

c04f33fc <.data+0x4eb3fc>:
c04f33fc:	e1a0c00d 	mov	ip, sp
c04f3400:	e92ddff0 	push	{r4, r5, r6, r7, r8, r9, sl, fp, ip, lr, pc}
c04f3404:	e24cb004 	sub	fp, ip, #4
c04f3408:	e24dd024 	sub	sp, sp, #36	@ 0x24
c04f340c:	e3a01c02 	mov	r1, #512	@ 0x200
c04f3410:	e59f24d8 	ldr	r2, [pc, #1240]	@ 0xc04f38f0
c04f3414:	e1a05000 	mov	r5, r0
c04f3418:	e590606c 	ldr	r6, [r0, #108]	@ 0x6c
c04f341c:	ebf6c31d 	bl	0xc02a4098
c04f3420:	e3500000 	cmp	r0, #0
c04f3424:	0a000002 	beq	0xc04f3434
c04f3428:	e5903000 	ldr	r3, [r0]
c04f342c:	e3530000 	cmp	r3, #0
c04f3430:	1a000001 	bne	0xc04f343c
c04f3434:	e59f04b8 	ldr	r0, [pc, #1208]	@ 0xc04f38f4
c04f3438:	ea000045 	b	0xc04f3554
c04f343c:	e59f44b4 	ldr	r4, [pc, #1204]	@ 0xc04f38f8
c04f3440:	e1a02003 	mov	r2, r3
c04f3444:	e59f14b0 	ldr	r1, [pc, #1200]	@ 0xc04f38fc
c04f3448:	e59f04b0 	ldr	r0, [pc, #1200]	@ 0xc04f3900
c04f344c:	e5843014 	str	r3, [r4, #20]
c04f3450:	eb000bab 	bl	0xc04f6304
c04f3454:	e1a00005 	mov	r0, r5
c04f3458:	e3a01c02 	mov	r1, #512	@ 0x200
c04f345c:	e59f24a0 	ldr	r2, [pc, #1184]	@ 0xc04f3904
c04f3460:	ebf6c30c 	bl	0xc02a4098
c04f3464:	e3500000 	cmp	r0, #0
c04f3468:	0a00002f 	beq	0xc04f352c
c04f346c:	e5903000 	ldr	r3, [r0]
c04f3470:	e3530000 	cmp	r3, #0
c04f3474:	0a00002c 	beq	0xc04f352c
c04f3478:	e1a00005 	mov	r0, r5
c04f347c:	e3a01c02 	mov	r1, #512	@ 0x200
c04f3480:	e59f2480 	ldr	r2, [pc, #1152]	@ 0xc04f3908
c04f3484:	e5843004 	str	r3, [r4, #4]
c04f3488:	ebf6c302 	bl	0xc02a4098
c04f348c:	e3500000 	cmp	r0, #0
c04f3490:	0a000025 	beq	0xc04f352c
c04f3494:	e5903000 	ldr	r3, [r0]
c04f3498:	e3530000 	cmp	r3, #0
c04f349c:	0a000022 	beq	0xc04f352c
c04f34a0:	e1a00005 	mov	r0, r5
c04f34a4:	e3a01c02 	mov	r1, #512	@ 0x200
c04f34a8:	e59f245c 	ldr	r2, [pc, #1116]	@ 0xc04f390c
c04f34ac:	e5843008 	str	r3, [r4, #8]
c04f34b0:	ebf6c2f8 	bl	0xc02a4098
c04f34b4:	e3500000 	cmp	r0, #0
c04f34b8:	0a00001b 	beq	0xc04f352c
c04f34bc:	e5903000 	ldr	r3, [r0]
c04f34c0:	e3530000 	cmp	r3, #0
c04f34c4:	0a000018 	beq	0xc04f352c
c04f34c8:	e1a00005 	mov	r0, r5
c04f34cc:	e3a01c02 	mov	r1, #512	@ 0x200
c04f34d0:	e59f2438 	ldr	r2, [pc, #1080]	@ 0xc04f3910
c04f34d4:	e584302c 	str	r3, [r4, #44]	@ 0x2c
c04f34d8:	ebf6c2ee 	bl	0xc02a4098
c04f34dc:	e3500000 	cmp	r0, #0
c04f34e0:	0a000011 	beq	0xc04f352c
c04f34e4:	e5902000 	ldr	r2, [r0]
c04f34e8:	e3520000 	cmp	r2, #0
c04f34ec:	0a00000e 	beq	0xc04f352c
c04f34f0:	e3560000 	cmp	r6, #0
c04f34f4:	e5842000 	str	r2, [r4]
c04f34f8:	e59f33f8 	ldr	r3, [pc, #1016]	@ 0xc04f38f8
c04f34fc:	e3a02001 	mov	r2, #1
c04f3500:	e5842034 	str	r2, [r4, #52]	@ 0x34
c04f3504:	1596200c 	ldrne	r2, [r6, #12]
c04f3508:	05846030 	streq	r6, [r4, #48]	@ 0x30
c04f350c:	15842030 	strne	r2, [r4, #48]	@ 0x30
c04f3510:	e5933030 	ldr	r3, [r3, #48]	@ 0x30
c04f3514:	e3530000 	cmp	r3, #0
c04f3518:	059f13dc 	ldreq	r1, [pc, #988]	@ 0xc04f38fc
c04f351c:	059f03f0 	ldreq	r0, [pc, #1008]	@ 0xc04f3914
c04f3520:	159f03f0 	ldrne	r0, [pc, #1008]	@ 0xc04f3918
c04f3524:	159f13d0 	ldrne	r1, [pc, #976]	@ 0xc04f38fc
c04f3528:	eb000b75 	bl	0xc04f6304
c04f352c:	e1a00005 	mov	r0, r5
c04f3530:	e3a01b02 	mov	r1, #2048	@ 0x800
c04f3534:	e59f23e0 	ldr	r2, [pc, #992]	@ 0xc04f391c
c04f3538:	ebf6c2d6 	bl	0xc02a4098
c04f353c:	e2507000 	subs	r7, r0, #0
c04f3540:	0a000002 	beq	0xc04f3550
c04f3544:	e5973000 	ldr	r3, [r7]
c04f3548:	e3530000 	cmp	r3, #0
c04f354c:	1a000004 	bne	0xc04f3564
c04f3550:	e59f03c8 	ldr	r0, [pc, #968]	@ 0xc04f3920
c04f3554:	e3e05012 	mvn	r5, #18
c04f3558:	e59f139c 	ldr	r1, [pc, #924]	@ 0xc04f38fc
c04f355c:	eb000b68 	bl	0xc04f6304
c04f3560:	ea0000df 	b	0xc04f38e4
c04f3564:	e59f33b8 	ldr	r3, [pc, #952]	@ 0xc04f3924
c04f3568:	e30810d0 	movw	r1, #32976	@ 0x80d0
c04f356c:	e593003c 	ldr	r0, [r3, #60]	@ 0x3c
c04f3570:	ebf08cf2 	bl	0xc0116940
c04f3574:	e2504000 	subs	r4, r0, #0
c04f3578:	03e0500b 	mvneq	r5, #11
c04f357c:	059f03a4 	ldreq	r0, [pc, #932]	@ 0xc04f3928
c04f3580:	0afffff4 	beq	0xc04f3558
c04f3584:	e59f636c 	ldr	r6, [pc, #876]	@ 0xc04f38f8
c04f3588:	e2840f9e 	add	r0, r4, #632	@ 0x278
c04f358c:	e2859008 	add	r9, r5, #8
c04f3590:	e5849274 	str	r9, [r4, #628]	@ 0x274
c04f3594:	e2861054 	add	r1, r6, #84	@ 0x54
c04f3598:	ebef23f2 	bl	0xc00bc568
c04f359c:	e5973000 	ldr	r3, [r7]
c04f35a0:	e59f1354 	ldr	r1, [pc, #852]	@ 0xc04f38fc
c04f35a4:	e1a02003 	mov	r2, r3
c04f35a8:	e59f037c 	ldr	r0, [pc, #892]	@ 0xc04f392c
c04f35ac:	e5843294 	str	r3, [r4, #660]	@ 0x294
c04f35b0:	eb000b53 	bl	0xc04f6304
c04f35b4:	e2842fa7 	add	r2, r4, #668	@ 0x29c
c04f35b8:	e3a00000 	mov	r0, #0
c04f35bc:	e3a01a02 	mov	r1, #8192	@ 0x2000
c04f35c0:	e3a030d0 	mov	r3, #208	@ 0xd0
c04f35c4:	ebed45b6 	bl	0xc0044ca4
c04f35c8:	e3500000 	cmp	r0, #0
c04f35cc:	e1a02000 	mov	r2, r0
c04f35d0:	e5840298 	str	r0, [r4, #664]	@ 0x298
c04f35d4:	1a000004 	bne	0xc04f35ec
c04f35d8:	e59f131c 	ldr	r1, [pc, #796]	@ 0xc04f38fc
c04f35dc:	e3e0500b 	mvn	r5, #11
c04f35e0:	e59f0348 	ldr	r0, [pc, #840]	@ 0xc04f3930
c04f35e4:	eb000b46 	bl	0xc04f6304
c04f35e8:	ea0000bb 	b	0xc04f38dc
c04f35ec:	e594329c 	ldr	r3, [r4, #668]	@ 0x29c
c04f35f0:	e59f1304 	ldr	r1, [pc, #772]	@ 0xc04f38fc
c04f35f4:	e59f0338 	ldr	r0, [pc, #824]	@ 0xc04f3934
c04f35f8:	eb000b41 	bl	0xc04f6304
c04f35fc:	e3a02005 	mov	r2, #5
c04f3600:	e3a00002 	mov	r0, #2
c04f3604:	e3a01004 	mov	r1, #4
c04f3608:	ebed5335 	bl	0xc00482e4
c04f360c:	e59f32e4 	ldr	r3, [pc, #740]	@ 0xc04f38f8
c04f3610:	e586000c 	str	r0, [r6, #12]
c04f3614:	e2840f9d 	add	r0, r4, #628	@ 0x274
c04f3618:	e5952034 	ldr	r2, [r5, #52]	@ 0x34
c04f361c:	e3520000 	cmp	r2, #0
c04f3620:	05952010 	ldreq	r2, [r5, #16]
c04f3624:	e58400cc 	str	r0, [r4, #204]	@ 0xcc
c04f3628:	e5842034 	str	r2, [r4, #52]	@ 0x34
c04f362c:	e3a02000 	mov	r2, #0
c04f3630:	e58420d0 	str	r2, [r4, #208]	@ 0xd0
c04f3634:	e5932030 	ldr	r2, [r3, #48]	@ 0x30
c04f3638:	e3520000 	cmp	r2, #0
c04f363c:	1a000006 	bne	0xc04f365c
c04f3640:	e5932034 	ldr	r2, [r3, #52]	@ 0x34
c04f3644:	e3520000 	cmp	r2, #0
c04f3648:	0a000003 	beq	0xc04f365c
c04f364c:	e5931000 	ldr	r1, [r3]
c04f3650:	e59f22e0 	ldr	r2, [pc, #736]	@ 0xc04f3938
c04f3654:	e2811004 	add	r1, r1, #4
c04f3658:	ebf72692 	bl	0xc02bd0a8
c04f365c:	e59f3294 	ldr	r3, [pc, #660]	@ 0xc04f38f8
c04f3660:	e5933034 	ldr	r3, [r3, #52]	@ 0x34
c04f3664:	e3530000 	cmp	r3, #0
c04f3668:	0a000056 	beq	0xc04f37c8
c04f366c:	e59470cc 	ldr	r7, [r4, #204]	@ 0xcc
c04f3670:	e3a01024 	mov	r1, #36	@ 0x24
c04f3674:	e1a00007 	mov	r0, r7
c04f3678:	ebf71e2d 	bl	0xc02baf34
c04f367c:	e3500000 	cmp	r0, #0
c04f3680:	e1a01000 	mov	r1, r0
c04f3684:	e1a06000 	mov	r6, r0
c04f3688:	1a00001f 	bne	0xc04f370c
c04f368c:	e1a0200d 	mov	r2, sp
c04f3690:	e24b6040 	sub	r6, fp, #64	@ 0x40
c04f3694:	e3c23d7f 	bic	r3, r2, #8128	@ 0x1fc0
c04f3698:	e1a00006 	mov	r0, r6
c04f369c:	e3c3303f 	bic	r3, r3, #63	@ 0x3f
c04f36a0:	e3a02014 	mov	r2, #20
c04f36a4:	e2878004 	add	r8, r7, #4
c04f36a8:	e1a0a006 	mov	sl, r6
c04f36ac:	e593300c 	ldr	r3, [r3, #12]
c04f36b0:	e286600c 	add	r6, r6, #12
c04f36b4:	e50b3048 	str	r3, [fp, #-72]	@ 0xffffffb8
c04f36b8:	ebf52890 	bl	0xc023d900
c04f36bc:	e51b3048 	ldr	r3, [fp, #-72]	@ 0xffffffb8
c04f36c0:	e50b6030 	str	r6, [fp, #-48]	@ 0xffffffd0
c04f36c4:	e50b6034 	str	r6, [fp, #-52]	@ 0xffffffcc
c04f36c8:	e50b303c 	str	r3, [fp, #-60]	@ 0xffffffc4
c04f36cc:	e59f3268 	ldr	r3, [pc, #616]	@ 0xc04f393c
c04f36d0:	e50b3038 	str	r3, [fp, #-56]	@ 0xffffffc8
c04f36d4:	e3a02002 	mov	r2, #2
c04f36d8:	e1a0100a 	mov	r1, sl
c04f36dc:	e1a00008 	mov	r0, r8
c04f36e0:	ebef2347 	bl	0xc00bc404
c04f36e4:	e1a00007 	mov	r0, r7
c04f36e8:	e3a01024 	mov	r1, #36	@ 0x24
c04f36ec:	ebf71e10 	bl	0xc02baf34
c04f36f0:	e2506000 	subs	r6, r0, #0
c04f36f4:	1a000001 	bne	0xc04f3700
c04f36f8:	eb000c47 	bl	0xc04f681c
