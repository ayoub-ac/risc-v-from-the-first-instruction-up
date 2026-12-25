// wrapper.sv - the core and everything around it that may do what it likes
module rvfi_wrapper (
    input clock, reset,
    `RVFI_OUTPUTS
);
    // [free
    (* keep *) `rvformal_rand_reg [31:0] i_rdata, d_rdata;
    (* keep *) `rvformal_rand_reg        i_ready, d_ready;
    (* keep *) `rvformal_rand_reg [2:0]  irq;
    // ]free
    (* keep *) wire        i_en, d_valid;
    (* keep *) wire [31:0] i_addr, d_addr, d_wdata;
    (* keep *) wire [3:0]  d_strb;
    (* keep *) wire [31:0] mepc, mtvec;

    rv_core core (
        .clk(clock), .rst(reset),
        .i_en(i_en), .i_addr(i_addr), .i_rdata(i_rdata), .i_ready(i_ready),
        .d_valid(d_valid), .d_addr(d_addr), .d_strb(d_strb),
        .d_wdata(d_wdata), .d_rdata(d_rdata), .d_ready(d_ready),
        .irq(irq), .seen_mepc(mepc), .seen_mtvec(mtvec),
        `RVFI_CONN
    );

    // [rules
    reg        i_kept = 0;             // this word was offered before
    reg [31:0] i_word;
    reg        d_open = 0;             // a request without an answer
    always @(posedge clock) begin
        i_kept <= !reset && i_ready && !i_en;
        i_word <= i_rdata;
        if (reset || d_ready)
            d_open <= !reset && d_valid;
    end
    always @* begin
        if (i_kept) assume (i_ready && i_rdata == i_word);
        if (!d_open) assume (d_ready);
    end
    // ]rules

`ifdef IMEM
    // [imem
    wire [31:0] at;                    // any address ...
    wire [15:0] what;                  // ... and what is there
    reg  [31:0] i_asked;
    rvfi_imem_check check (.clock(clock), .reset(reset), .enable(1'b1),
        .imem_addr(at), .imem_data(what), `RVFI_CONN);
    always @(posedge clock)
        if (i_en) i_asked <= i_addr;
    always @* if (i_ready) begin
        if (i_asked     == at) assume (i_rdata[15:0]  == what);
        if (i_asked + 2 == at) assume (i_rdata[31:16] == what);
    end
    // ]imem
`endif
`ifdef DMEM
    // [dmem
    wire [31:0] at;                    // any address
    reg  [31:0] word, answer;
    reg         ours = 0;              // the open request is a load of it
    integer     k;
    rvfi_dmem_check check (.clock(clock), .reset(reset), .enable(1'b1),
        .dmem_addr(at), `RVFI_CONN);
    always @(posedge clock) if (d_ready) begin
        ours   <= d_valid && d_strb == 0 && d_addr[31:2] == at[31:2];
        answer <= word;
        if (!reset && d_valid && d_addr[31:2] == at[31:2])
            for (k = 0; k < 4; k = k + 1)
                if (d_strb[k]) word[8*k +: 8] <= d_wdata[8*k +: 8];
    end
    always @* if (ours && d_ready) assume (d_rdata == answer);
    // ]dmem
`endif
`ifdef TRAPS
    // [traps
    reg [31:0] next = 0;               // here the program goes on
    always @(posedge clock)
        if (!reset && rvfi_valid) begin
            if (rvfi_intr) begin       // the first one of a handler
                assert (rvfi_pc_rdata == mtvec);
                assert (mepc == next);
            end
            if (rvfi_trap)             // it has done nothing
                assert (rvfi_mem_wmask == 0 && rvfi_rd_addr == 0);
            next <= rvfi_trap ? rvfi_pc_rdata : rvfi_pc_wdata;
        end
    // ]traps
`endif
`ifdef FAIR
    // [fair
    reg [1:0] waits = 0;               // nobody waits for ever
    always @(posedge clock)
        waits <= i_ready && d_ready ? 0 : waits + 1;
    always @* assume (waits < 3 && irq == 0);
    // ]fair
`endif
endmodule
