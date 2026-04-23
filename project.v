module bist_hardware(clk,rst,bistmode,bistpass,bistdone,cut_scanmode,
                     cut_sdi,cut_sdo);
  input          clk;
  input          rst;
  input          bistmode;
  output         bistpass;
  output         bistdone;
  output         cut_scanmode;
  output  [3:0]  cut_sdi;
  input   [3:0]  cut_sdo;

  // -------------------------------------------------------
  // Registers
  // -------------------------------------------------------
  reg         bistdone;
  reg         bistpass;
  reg         cut_scanmode;
  reg         active;          // BIST session is running

  reg [15:0]  lfsr;            // pseudo-random pattern generator
  reg [15:0]  misr;            // multiple-input signature register
  reg [5:0]   shift_count;     // counts shift cycles (0 to 57)
  reg [11:0]  pattern_count;   // counts patterns (0 to 2999)

  // -------------------------------------------------------
  // LFSR -> feeds scan chain inputs
  // Primitive polynomial: x^16 + x^5 + x^4 + x^3 + 1
  // Tap 4 different bits for the 4 scan chain inputs
  // -------------------------------------------------------
  wire lfsr_feedback = lfsr[15] ^ lfsr[4] ^ lfsr[3] ^ lfsr[2];

  assign #1 cut_sdi[0] = lfsr[0];
  assign #1 cut_sdi[1] = lfsr[5];
  assign #1 cut_sdi[2] = lfsr[10];
  assign #1 cut_sdi[3] = lfsr[15];

  // -------------------------------------------------------
  // Parameters
  // -------------------------------------------------------
  parameter SCAN_LEN    = 58;     // longest scan chain length
  parameter NUM_PATTERNS = 3000;  // number of test patterns

  // -------------------------------------------------------
  // BIST Controller FSM
  // -------------------------------------------------------
  // States:
  //   IDLE    - waiting for rst+bistmode
  //   SHIFT   - shifting pattern into scan chains (scanmode=1)
  //   CAPTURE - one cycle with scanmode=0 to capture response
  //   DONE    - testing complete, results available
  // -------------------------------------------------------
  reg [1:0] state;
  parameter IDLE    = 2'd0;
  parameter SHIFT   = 2'd1;
  parameter CAPTURE = 2'd2;
  parameter DONE    = 2'd3;

  always @(posedge clk) begin
    if (rst) begin
      // Reset everything
      state         <= IDLE;
      bistdone      <= 0;
      bistpass      <= 0;
      cut_scanmode  <= 0;
      active        <= 0;
      lfsr          <= 16'hACE1;   // non-zero seed
      misr          <= 16'h0000;   // start MISR at 0
      shift_count   <= 0;
      pattern_count <= 0;

      if (bistmode) begin
        // rst + bistmode together initiates BIST
        active <= 1;
      end

    end else if (active) begin
      case (state)

        IDLE: begin
          // Start shifting the first pattern
          state        <= SHIFT;
          cut_scanmode <= 1;
          shift_count  <= 0;
        end

        SHIFT: begin
          // Shift LFSR
          lfsr <= {lfsr[14:0], lfsr_feedback};

          // Compact response into MISR (XOR scan-out into MISR with feedback)
          // MISR feedback uses same polynomial: x^16 + x^5 + x^4 + x^3 + 1
          misr[15] <= misr[14];
          misr[14] <= misr[13];
          misr[13] <= misr[12];
          misr[12] <= misr[11];
          misr[11] <= misr[10];
          misr[10] <= misr[9];
          misr[9]  <= misr[8];
          misr[8]  <= misr[7];
          misr[7]  <= misr[6];
          misr[6]  <= misr[5];
          misr[5]  <= misr[4];
          misr[4]  <= misr[3]  ^ (misr[15] ^ cut_sdo[2]);
          misr[3]  <= misr[2]  ^ (misr[15] ^ cut_sdo[1]);
          misr[2]  <= misr[1]  ^ (misr[15] ^ cut_sdo[0]);
          misr[1]  <= misr[0];
          misr[0]  <= (misr[15] ^ cut_sdo[3]);

          shift_count <= shift_count + 1;

          if (shift_count == SCAN_LEN - 1) begin
            // Done shifting this pattern, go to capture
            cut_scanmode <= 0;
            state        <= CAPTURE;
          end
        end

        CAPTURE: begin
          // One system clock cycle with scanmode=0
          // CUT captures new values into flip-flops
          pattern_count <= pattern_count + 1;

          if (pattern_count == NUM_PATTERNS - 1) begin
            // All patterns applied, go to done
            state <= DONE;
          end else begin
            // Start shifting next pattern
            cut_scanmode <= 1;
            shift_count  <= 0;
            state        <= SHIFT;
          end
        end

        DONE: begin
          // Compare MISR signature to golden value
          if (misr == 16'h4eab)
            bistpass <= 1;  // fault-free: signature matches
          else
            bistpass <= 0;  // faulty: signature mismatch
          bistdone <= 1;
          active   <= 0;
        end

      endcase
    end
  end

endmodule


module chip(clk,rst,pi,po,bistmode,bistdone,bistpass);
   input         clk;
   input 	 rst;
   input  [35:0] pi;
   output [48:0] po;
   input 	 bistmode;
   output 	 bistdone;
   output 	 bistpass;

   wire 	 cut_scanmode;
   wire [3:0] 	 cut_sdi,cut_sdo;


   scan_cut circuit(bistmode,cut_scanmode,clk,rst,cut_sdi, pi, po, cut_sdo);
   bist_hardware bist( clk,rst,bistmode,bistpass,bistdone,cut_scanmode,
                       cut_sdi,cut_sdo);
  
endmodule