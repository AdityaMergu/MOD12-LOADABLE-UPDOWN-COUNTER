//-------------------------------- INTERFACE --------------------------------//
interface count_if(input bit clk);

logic [3:0] din;
logic [3:0] count;
logic load;
logic up_down;
logic rst;

clocking dr_cb @(posedge clk);
    default input #1 output #1;
    output din, load, up_down, rst;
endclocking

clocking wr_cb @(posedge clk);
    default input #1 output #1;
    input din, load, up_down, rst;
endclocking

clocking rd_cb @(posedge clk);
    default input #1 output #1;
    input count;
endclocking

modport DRV (clocking dr_cb);
modport WR_MON (clocking wr_cb);
modport RD_MON (clocking rd_cb);

endinterface



//-------------------------------------------------------------------------------------------------//

//-------------------------------- RTL --------------------------------//
module counter(
    input logic clk,
    input logic [3:0] din,
    input logic load,
    input logic up_down,
    input logic rst,
    output logic [3:0] count
);

always_ff @(posedge clk) begin
   if (rst)
      count <= 0;
   else if (load)
      count <= din;
   else begin
      if (up_down) begin
         if (count == 11) count <= 0;
         else count <= count + 1;
      end
      else begin
         if (count == 0) count <= 11;
         else count <= count - 1;
      end
   end
end

/*// assertions
//property p_reset;
// RESET ASSERTION
property p_reset;
  @(posedge clock) rst |=> (count == 0);
endproperty
assert property(p_reset);

// RANGE ASSERTION (ignore X)
property p_range;
  @(posedge clock) disable iff(rst || $isunknown(count))
    count inside {[0:11]};
endproperty
assert property(p_range);*/

// ================= ASSERTIONS =================

// RESET ASSERTION
property p_reset;
  @(posedge clk)
  rst |=> (count == 0);
endproperty

a_reset: assert property(p_reset)
  else $error("RESET FAILED: count != 0");


// LOAD ASSERTION
property p_load;
  @(posedge clk)
  disable iff (rst)
  load |=> (count == $past(din));
endproperty

a_load: assert property(p_load)
  else $error("LOAD FAILED");


// UP COUNT ASSERTION
property p_up;
  @(posedge clk)
  disable iff (rst || load)
  (up_down )
    |=> (count == ($past(count)== 4'd11) ? 4'd0 : $past(count) + 1'd1);
endproperty

a_up: assert property(p_up)
  else $error("UP COUNT FAILED");


// DOWN COUNT ASSERTION
property p_down;
  @(posedge clk)
  disable iff (rst || load)
  (!up_down)
    |=> (count == ($past(count) == 4'd0) ? 4'd11 : $past(count) - 1'd1);
endproperty

a_down: assert property(p_down)
  else $error("DOWN COUNT FAILED");


// ==============================================



endmodule


//-------------------------------------------------------------------------------------------------//




class count_trans;

rand logic [3:0] din;
rand logic load;
rand logic up_down;
rand logic rst;
logic [3:0] count;

constraint c1 { din inside {[0:11]}; }
constraint c2 { load inside {0,1}; }
constraint c3 { up_down inside {0,1}; }
constraint c4 { rst inside {0,1}; }

constraint c_load {
  load dist {1 := 30, 0 := 70};
}

constraint c_updown {
  up_down dist {1 := 50, 0 := 50};
}

constraint c_rst {
  rst dist {1 := 10, 0 := 90};
}


//static int no_of_transactions;

task display(string name);
    $display("%t [%s] din=%0d load=%0d up_down=%0d count=%0d rst=%0d",
              $time,name, din, load, up_down, count, rst);
  endtask

endclass

//-------------------------------------------------------------------------------------------------//





class count_gen;
    count_trans trans_h;
    count_trans data2send;

    mailbox #(count_trans) gen2dr;

    function new(mailbox #(count_trans) gen2dr);
        this.gen2dr = gen2dr;
        this.trans_h = new;
    endfunction

    task start();
    fork
    	begin
        for(int i=0; i<top.no_of_transactions; i++) begin
            assert(trans_h.randomize());
            data2send = new trans_h;
            gen2dr.put(data2send);
	    $display("generator");
	  //  #2;
	    trans_h.display("GEN");
        end
	end
    join_none
    endtask
endclass

//-----------------------------------------------------------------------------------------------------------//

class count_driver;

    virtual count_if.DRV dr_if;
    mailbox #(count_trans) gen2dr;
    count_trans data2drv;

    function new(virtual count_if.DRV dr_if,
                 mailbox #(count_trans) gen2dr);
        this.dr_if = dr_if;
        this.gen2dr = gen2dr;
    endfunction

    virtual task drive();
     // @(dr_if.dr_cb);
      dr_if.dr_cb.din    <= data2drv.din;
      dr_if.dr_cb.load   <= data2drv.load;
      dr_if.dr_cb.rst    <= data2drv.rst;
      dr_if.dr_cb.up_down <= data2drv.up_down;
      @(dr_if.dr_cb);

       //repeat(2) @(dr_if.dr_cb);
 	//dr_if.dr_cb.load   <= 0;

    endtask: drive

    
   virtual task start();
      
      
       @(dr_if.dr_cb);
  	 dr_if.dr_cb.rst <= 1;
 	 // dr_if.dr_cb.load <= 0;
 	  //dr_if.dr_cb.din <= 0;
 	//  dr_if.dr_cb.up_down <= 0;

  	 @(dr_if.dr_cb);

  	 dr_if.dr_cb.rst <= 0;
     fork
     forever
            begin
               gen2dr.get(data2drv);
               drive();
	       $display("driver");
	       data2drv.display("DRV");

            end
      join_none
   endtask: start

endclass

//--------------------------------------------------------------------------------------------------------//



class count_wr_mon;

    virtual count_if.WR_MON wrmon_if;

    count_trans data2rm, wr_data;

    mailbox #(count_trans) mon2rm;

    function new(virtual count_if.WR_MON wrmon_if,
                 mailbox #(count_trans) mon2rm);
        this.wrmon_if = wrmon_if;
        this.mon2rm   = mon2rm;
	wr_data = new();

    endfunction

    virtual task monitor();
        @(wrmon_if.wr_cb);
      //  wait(wrmon_if.wr_cb.load == 1);
      //  @(wrmon_if.wr_cb);

       // wr_data = new();

        wr_data.rst     = wrmon_if.wr_cb.rst;
        wr_data.up_down = wrmon_if.wr_cb.up_down;
        wr_data.load    = wrmon_if.wr_cb.load;
        wr_data.din     = wrmon_if.wr_cb.din;


    endtask

    virtual task start();
      fork
        forever begin
            monitor();


	    //wr_data = new();
            data2rm = new wr_data;
      /*      data2rm.rst     = wr_data.rst;
            data2rm.up_down = wr_data.up_down;
            data2rm.load    = wr_data.load;
            data2rm.din     = wr_data.din;*/

	    $display("write monitor");
	    

            mon2rm.put(data2rm);

            wr_data.display("WMON");
        end
      join_none
    endtask

endclass






//--------------------------------------------------------------------------------------------------------//





class count_rd_mon;

    virtual count_if.RD_MON rdmon_if;

    count_trans data2sb, rd_data;

    mailbox #(count_trans) mon2sb;

    function new(virtual count_if.RD_MON rdmon_if,
                 mailbox #(count_trans) mon2sb);
        this.rdmon_if = rdmon_if;
        this.mon2sb   = mon2sb;
	rd_data = new();

    endfunction

    virtual task monitor();
      // repeat(2)
       @(rdmon_if.rd_cb);
       // #1;
        //rd_data = new();
        rd_data.count = rdmon_if.rd_cb.count;
	 rd_data.display("RMON");
    endtask

    task start();
      fork
        forever begin
            monitor();

	    //rd_data = new();
            data2sb = new rd_data;
           // data2sb.count = rd_data.count;
	   $display("read monitor");

            mon2sb.put(data2sb);

           // rd_data.display("RMON");
        end
      join_none
    endtask

endclass









//--------------------------------------------------------------------------------------------------------//


class count_model;

mailbox #(count_trans) wr2rm, rm2sb;
bit [3:0] ref_count=0;

count_trans tr; //exp;

function new(mailbox #(count_trans) wr2rm,
             mailbox #(count_trans) rm2sb);
   this.wr2rm = wr2rm;
   this.rm2sb = rm2sb;
  // ref_count = 0;
endfunction

virtual task count_operation();

   if (tr.rst)
      ref_count = 0;
   else if (tr.load)
      ref_count = tr.din;
   else if (tr.up_down) begin
      if (ref_count == 11)
         ref_count = 0;
      else
         ref_count = ref_count + 1;
   end
   else begin
      if (ref_count == 0)
         ref_count = 11;
      else
         ref_count = ref_count - 1;
   end
	
endtask

task start();
   fork 
   forever
   begin
      wr2rm.get(tr);
      tr.count = ref_count;
      rm2sb.put(tr);
      count_operation();
      $display("ref_model");

      //exp = new();
     // exp.count = ref_count;

      
   end
   join_none
endtask

endclass



//--------------------------------------------------------------------------------------------------------//




class count_sb;

    count_trans rm_data;
    count_trans sb_data;
   // count_trans cov;

 //   int data_verified;
   int unsigned count;
   int rm_data_count = 0;
   int sb_data_count = 0;

    mailbox #(count_trans) ref2sb;
    mailbox #(count_trans) rdm2sb;

    event DONE;

   /* covergroup counter_coverage;
      option.per_instance = 1;

      DIN : coverpoint cov.din {
        bins ZERO = {0};
        bins LOW  = {[1:5]};
        bins HIGH = {[6:10]};
        bins MAX  = {11};
      }

      COUNT : coverpoint cov.count {
        bins ZERO = {0};
        bins LOW  = {[1:5]};
        bins HIGH = {[6:10]};
        bins MAX  = {11};
      }
    endgroup*/

    function new(mailbox #(count_trans) ref2sb,
                 mailbox #(count_trans) rdm2sb);
        this.ref2sb = ref2sb;
        this.rdm2sb = rdm2sb;
       // counter_coverage = new();
    endfunction

  //  count_trans q[$];
/*
    task check(count_trans rdata);
        data_verified++;
        if(data_verified >= no_of_transactions)
            ->DONE;
    endtask*/

   /* task start();
        fork
            repeat(no_of_transactions) begin

                ref2sb.get(rm_data);
                q.push_back(rm_data);

                rdm2sb.get(sb_data);
                rm_data = q.pop_front();

                cov = new();
                cov.din   = rm_data.din;
                cov.count = sb_data.count;

                counter_coverage.sample();

                rm_data.display("EXP");
                sb_data.display("ACT");

                check(sb_data);
            end
        join_none
    endtask*/

   virtual function void report();
   	$display("------------------------SCOREBOARD REPORT-------------------------");
	$display("REF MODEL DATA COUNT = %0d,     SB DATA COUNT = %0d,       TOTAL COUNT = %0d", rm_data_count, sb_data_count, count);
	$display("------------------------------------------------------------------");
  endfunction


    task start();
   fork
   forever begin
      ref2sb.get(rm_data);
      rm_data_count++;
      rdm2sb.get(sb_data);
      sb_data_count++;
      

//	$display("scoreboard");
      //rm_data.display("REF MOD");
     // sb_data.display("SB DATA");

      if(rm_data.count != sb_data.count) begin
         $display("MISMATCH exp=%0d act=%0d", rm_data.count, sb_data.count);
         $stop;
      end
      else
      begin
      $display("DATA MATCH");
       rm_data.display("REF MOD");
       sb_data.display("SB DATA");
       end

      count++;

      if (count >= top.no_of_transactions)
         ->DONE;
   end
   join_none
endtask





endclass

//-------------------------------------------------------------------------------------------------


class counter_env;

   virtual count_if.DRV drv_if;
   virtual count_if.WR_MON wr_mon_if;
   virtual count_if.RD_MON rd_mon_if;

   mailbox #(count_trans) gen2drv = new();
   mailbox #(count_trans) wr2rm   = new();
   mailbox #(count_trans) rm2sb   = new();
   mailbox #(count_trans) rd2sb   = new();

   count_gen gen;
   count_driver drv;
   count_wr_mon wmon;
   count_rd_mon rmon;
   count_model model;
   count_sb sb;

   function new(virtual count_if.DRV drv_if,
                virtual count_if.WR_MON wr_mon_if,
                virtual count_if.RD_MON rd_mon_if);
      this.drv_if    = drv_if;
      this.wr_mon_if = wr_mon_if;
      this.rd_mon_if = rd_mon_if;
   endfunction

   task build();
      gen   = new(gen2drv);
      drv   = new(drv_if, gen2drv);
      wmon  = new(wr_mon_if, wr2rm);
      rmon  = new(rd_mon_if, rd2sb);
      model = new(wr2rm, rm2sb);
      sb    = new(rm2sb, rd2sb);
   endtask

   task run();
      build();
     // fork
         gen.start();
         drv.start();
         wmon.start();
         rmon.start();
         model.start();
         sb.start();
    //  join_none

      wait(sb.DONE.triggered);
      sb.report();
     // $finish;
   endtask

endclass




//-------------------------------------------------------------------------------------------------

class count_test;

   virtual count_if.DRV drv_if;
   virtual count_if.WR_MON wr_mon_if;
   virtual count_if.RD_MON rd_mon_if;

   counter_env env;

   function new(virtual count_if.DRV drv_if,
                virtual count_if.WR_MON wr_mon_if,
                virtual count_if.RD_MON rd_mon_if);
      this.drv_if    = drv_if;
      this.wr_mon_if = wr_mon_if;
      this.rd_mon_if = rd_mon_if;
   endfunction

   task run();
      env = new(drv_if, wr_mon_if, rd_mon_if);
      env.run();
   endtask

endclass



//-------------------------------------------------------------------------------------------------



module top;

 // import count_pkg::*;
 int no_of_transactions;

  bit clk;
  parameter cycle = 10;

 always #(cycle/2) clk = ~clk;

  count_if intf(clk);

  counter dut(
    .clk(clk),
    .din(intf.din),
    .load(intf.load),
    .up_down(intf.up_down),
    .rst(intf.rst),
    .count(intf.count)
  );

  count_test t;

  initial begin
    no_of_transactions = 50;

    t = new(intf, intf, intf);
    t.run();

   // #1000;
    $finish;
  end

endmodule

//------------------------------------------------------------------------------------------------
