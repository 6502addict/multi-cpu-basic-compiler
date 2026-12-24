5 REM 10000 tours de boucle en entiers
10 S%=0
20 FOR I%=1 TO 100:FOR J%=1 TO 100
30 S%=S%+1:IF S%>100 THEN S%=0
40 NEXT J%:NEXT I%
50 ?S%

