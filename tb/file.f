// 64 bit option for AWS labs
-64

-uvmhome /home/cc/mnt/XCELIUM2309/tools/methodology/UVM/CDNS-1.1d

+UVM_TESTNAME=testbench_lib
+UVM_VERBOSITY=UVM_HIGH
+SVSEED=random

-timescale 1ns/1ns

// -gui 
// -access 
// rwc

// include directories
//*** add incdir include directories here

-incdir ../sv

// compile files
//*** add compile files here

../sv/ce_pkg.sv
../sv/ce_if.sv

// RTL INCLUDING

top.sv