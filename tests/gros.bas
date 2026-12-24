1 DIM A(10),B%(3,3),N$(2):GOTO 100
2 G=G+1:RETURN
100 A=1:B%=1:C=A*2+B%:A(3)=C:B%(2,3)=B%+1
101 N$(1)="block 1 of the test":S$=N$(1)
102 FOR I%=1 TO 3:C=C+I%:NEXT:GOSUB 2
103 IF S$=N$(1) AND C>0 THEN PRINT S$;":";C;A(3);B%(2,3);G;INT(SQR(1))
104 IF NOT S$=N$(1) THEN PRINT "bad"
200 A=2:B%=2:C=A*2+B%:A(3)=C:B%(2,3)=B%+1
201 N$(1)="block 2 of the test":S$=N$(1)
202 FOR I%=1 TO 3:C=C+I%:NEXT:GOSUB 2
203 IF S$=N$(1) AND C>0 THEN PRINT S$;":";C;A(3);B%(2,3);G;INT(SQR(4))
204 IF NOT S$=N$(1) THEN PRINT "bad"
300 A=3:B%=3:C=A*2+B%:A(3)=C:B%(2,3)=B%+1
301 N$(1)="block 3 of the test":S$=N$(1)
302 FOR I%=1 TO 3:C=C+I%:NEXT:GOSUB 2
303 IF S$=N$(1) AND C>0 THEN PRINT S$;":";C;A(3);B%(2,3);G;INT(SQR(9))
304 IF NOT S$=N$(1) THEN PRINT "bad"
400 A=4:B%=4:C=A*2+B%:A(3)=C:B%(2,3)=B%+1
401 N$(1)="block 4 of the test":S$=N$(1)
402 FOR I%=1 TO 3:C=C+I%:NEXT:GOSUB 2
403 IF S$=N$(1) AND C>0 THEN PRINT S$;":";C;A(3);B%(2,3);G;INT(SQR(16))
404 IF NOT S$=N$(1) THEN PRINT "bad"
500 A=5:B%=5:C=A*2+B%:A(3)=C:B%(2,3)=B%+1
501 N$(1)="block 5 of the test":S$=N$(1)
502 FOR I%=1 TO 3:C=C+I%:NEXT:GOSUB 2
503 IF S$=N$(1) AND C>0 THEN PRINT S$;":";C;A(3);B%(2,3);G;INT(SQR(25))
504 IF NOT S$=N$(1) THEN PRINT "bad"
600 A=6:B%=6:C=A*2+B%:A(3)=C:B%(2,3)=B%+1
601 N$(1)="block 6 of the test":S$=N$(1)
602 FOR I%=1 TO 3:C=C+I%:NEXT:GOSUB 2
603 IF S$=N$(1) AND C>0 THEN PRINT S$;":";C;A(3);B%(2,3);G;INT(SQR(36))
604 IF NOT S$=N$(1) THEN PRINT "bad"
700 A=7:B%=7:C=A*2+B%:A(3)=C:B%(2,3)=B%+1
701 N$(1)="block 7 of the test":S$=N$(1)
702 FOR I%=1 TO 3:C=C+I%:NEXT:GOSUB 2
703 IF S$=N$(1) AND C>0 THEN PRINT S$;":";C;A(3);B%(2,3);G;INT(SQR(49))
704 IF NOT S$=N$(1) THEN PRINT "bad"
800 A=8:B%=8:C=A*2+B%:A(3)=C:B%(2,3)=B%+1
801 N$(1)="block 8 of the test":S$=N$(1)
802 FOR I%=1 TO 3:C=C+I%:NEXT:GOSUB 2
803 IF S$=N$(1) AND C>0 THEN PRINT S$;":";C;A(3);B%(2,3);G;INT(SQR(64))
804 IF NOT S$=N$(1) THEN PRINT "bad"
900 A=9:B%=9:C=A*2+B%:A(3)=C:B%(2,3)=B%+1
901 N$(1)="block 9 of the test":S$=N$(1)
902 FOR I%=1 TO 3:C=C+I%:NEXT:GOSUB 2
903 IF S$=N$(1) AND C>0 THEN PRINT S$;":";C;A(3);B%(2,3);G;INT(SQR(81))
904 IF NOT S$=N$(1) THEN PRINT "bad"
1000 A=10:B%=10:C=A*2+B%:A(3)=C:B%(2,3)=B%+1
1001 N$(1)="block 10 of the test":S$=N$(1)
1002 FOR I%=1 TO 3:C=C+I%:NEXT:GOSUB 2
1003 IF S$=N$(1) AND C>0 THEN PRINT S$;":";C;A(3);B%(2,3);G;INT(SQR(100))
1004 IF NOT S$=N$(1) THEN PRINT "bad"
1100 A=11:B%=11:C=A*2+B%:A(3)=C:B%(2,3)=B%+1
1101 N$(1)="block 11 of the test":S$=N$(1)
1102 FOR I%=1 TO 3:C=C+I%:NEXT:GOSUB 2
1103 IF S$=N$(1) AND C>0 THEN PRINT S$;":";C;A(3);B%(2,3);G;INT(SQR(121))
1104 IF NOT S$=N$(1) THEN PRINT "bad"
1200 A=12:B%=12:C=A*2+B%:A(3)=C:B%(2,3)=B%+1
1201 N$(1)="block 12 of the test":S$=N$(1)
1202 FOR I%=1 TO 3:C=C+I%:NEXT:GOSUB 2
1203 IF S$=N$(1) AND C>0 THEN PRINT S$;":";C;A(3);B%(2,3);G;INT(SQR(144))
1204 IF NOT S$=N$(1) THEN PRINT "bad"
1300 A=13:B%=13:C=A*2+B%:A(3)=C:B%(2,3)=B%+1
1301 N$(1)="block 13 of the test":S$=N$(1)
1302 FOR I%=1 TO 3:C=C+I%:NEXT:GOSUB 2
1303 IF S$=N$(1) AND C>0 THEN PRINT S$;":";C;A(3);B%(2,3);G;INT(SQR(169))
1304 IF NOT S$=N$(1) THEN PRINT "bad"
1400 A=14:B%=14:C=A*2+B%:A(3)=C:B%(2,3)=B%+1
1401 N$(1)="block 14 of the test":S$=N$(1)
1402 FOR I%=1 TO 3:C=C+I%:NEXT:GOSUB 2
1403 IF S$=N$(1) AND C>0 THEN PRINT S$;":";C;A(3);B%(2,3);G;INT(SQR(196))
1404 IF NOT S$=N$(1) THEN PRINT "bad"
1500 A=15:B%=15:C=A*2+B%:A(3)=C:B%(2,3)=B%+1
1501 N$(1)="block 15 of the test":S$=N$(1)
1502 FOR I%=1 TO 3:C=C+I%:NEXT:GOSUB 2
1503 IF S$=N$(1) AND C>0 THEN PRINT S$;":";C;A(3);B%(2,3);G;INT(SQR(225))
1504 IF NOT S$=N$(1) THEN PRINT "bad"
1600 A=16:B%=16:C=A*2+B%:A(3)=C:B%(2,3)=B%+1
1601 N$(1)="block 16 of the test":S$=N$(1)
1602 FOR I%=1 TO 3:C=C+I%:NEXT:GOSUB 2
1603 IF S$=N$(1) AND C>0 THEN PRINT S$;":";C;A(3);B%(2,3);G;INT(SQR(256))
1604 IF NOT S$=N$(1) THEN PRINT "bad"
1700 A=17:B%=17:C=A*2+B%:A(3)=C:B%(2,3)=B%+1
1701 N$(1)="block 17 of the test":S$=N$(1)
1702 FOR I%=1 TO 3:C=C+I%:NEXT:GOSUB 2
1703 IF S$=N$(1) AND C>0 THEN PRINT S$;":";C;A(3);B%(2,3);G;INT(SQR(289))
1704 IF NOT S$=N$(1) THEN PRINT "bad"
1800 A=18:B%=18:C=A*2+B%:A(3)=C:B%(2,3)=B%+1
1801 N$(1)="block 18 of the test":S$=N$(1)
1802 FOR I%=1 TO 3:C=C+I%:NEXT:GOSUB 2
1803 IF S$=N$(1) AND C>0 THEN PRINT S$;":";C;A(3);B%(2,3);G;INT(SQR(324))
1804 IF NOT S$=N$(1) THEN PRINT "bad"
1900 A=19:B%=19:C=A*2+B%:A(3)=C:B%(2,3)=B%+1
1901 N$(1)="block 19 of the test":S$=N$(1)
1902 FOR I%=1 TO 3:C=C+I%:NEXT:GOSUB 2
1903 IF S$=N$(1) AND C>0 THEN PRINT S$;":";C;A(3);B%(2,3);G;INT(SQR(361))
1904 IF NOT S$=N$(1) THEN PRINT "bad"
2000 A=20:B%=20:C=A*2+B%:A(3)=C:B%(2,3)=B%+1
2001 N$(1)="block 20 of the test":S$=N$(1)
2002 FOR I%=1 TO 3:C=C+I%:NEXT:GOSUB 2
2003 IF S$=N$(1) AND C>0 THEN PRINT S$;":";C;A(3);B%(2,3);G;INT(SQR(400))
2004 IF NOT S$=N$(1) THEN PRINT "bad"
2100 A=21:B%=21:C=A*2+B%:A(3)=C:B%(2,3)=B%+1
2101 N$(1)="block 21 of the test":S$=N$(1)
2102 FOR I%=1 TO 3:C=C+I%:NEXT:GOSUB 2
2103 IF S$=N$(1) AND C>0 THEN PRINT S$;":";C;A(3);B%(2,3);G;INT(SQR(441))
2104 IF NOT S$=N$(1) THEN PRINT "bad"
2200 A=22:B%=22:C=A*2+B%:A(3)=C:B%(2,3)=B%+1
2201 N$(1)="block 22 of the test":S$=N$(1)
2202 FOR I%=1 TO 3:C=C+I%:NEXT:GOSUB 2
2203 IF S$=N$(1) AND C>0 THEN PRINT S$;":";C;A(3);B%(2,3);G;INT(SQR(484))
2204 IF NOT S$=N$(1) THEN PRINT "bad"
2300 A=23:B%=23:C=A*2+B%:A(3)=C:B%(2,3)=B%+1
2301 N$(1)="block 23 of the test":S$=N$(1)
2302 FOR I%=1 TO 3:C=C+I%:NEXT:GOSUB 2
2303 IF S$=N$(1) AND C>0 THEN PRINT S$;":";C;A(3);B%(2,3);G;INT(SQR(529))
2304 IF NOT S$=N$(1) THEN PRINT "bad"
2400 A=24:B%=24:C=A*2+B%:A(3)=C:B%(2,3)=B%+1
2401 N$(1)="block 24 of the test":S$=N$(1)
2402 FOR I%=1 TO 3:C=C+I%:NEXT:GOSUB 2
2403 IF S$=N$(1) AND C>0 THEN PRINT S$;":";C;A(3);B%(2,3);G;INT(SQR(576))
2404 IF NOT S$=N$(1) THEN PRINT "bad"
2500 END