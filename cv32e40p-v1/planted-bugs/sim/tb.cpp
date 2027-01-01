// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// tb.cpp: run a program on cv32e40p_core with random bus timing, and print every store that the core makes
// usage: sim <program.bin> <seed> <longest latency> [1]        1: the timer interrupt toggles at random from the start
// The program is at address 0 of a memory of 16 KiB.  It ends with a store to 0x7fc.  Other stores control the interrupts:
//   0x7f0  irq_i gets this value
//   0x7f4  irq_i gets this value 600 cycles later
//   0x7f8  1: the timer interrupt toggles at random
// The last line is END, or HANG after 400,000 cycles without a store, or LIMIT after 40,000,000 cycles or 20,000 stores.

#include "Vcv32e40p_core.h"
#include "verilated.h"
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <deque>
#include <vector>

struct Response {
  uint32_t data;
  long time;
};

int main(int argc, char** argv) {
  if (argc < 4) return 2;
  srand(atoi(argv[2]));
  const int latency = atoi(argv[3]);
  std::vector<uint32_t> memory(4096, 0);
  FILE* program = fopen(argv[1], "rb");
  if (!program || fread(memory.data(), 1, 16384, program) == 0) return 2;
  fclose(program);

  std::deque<Response> fetches, loads;  // granted transfers whose response is still to come
  long last_store = 0, change_at = 0, stores = 0;
  bool toggling = argc > 4 && atoi(argv[4]) == 1, timer = false;
  uint32_t level = 0, next_level = 0;

  auto* core = new Vcv32e40p_core;
  core->rst_ni = 0;
  core->clk_i = 0;
  core->fetch_enable_i = 1;
  core->boot_addr_i = 0;
  core->mtvec_addr_i = 0;
  core->hart_id_i = 0;
  core->pulp_clock_en_i = 0;
  core->scan_cg_en_i = 0;
  core->debug_req_i = 0;
  core->eval();

  for (long time = 0; time < 40000000; time++) {
    // the inputs change while the clock is low
    core->rst_ni = time > 4;
    core->instr_rvalid_i = !fetches.empty() && fetches.front().time <= time;
    core->instr_rdata_i = core->instr_rvalid_i ? fetches.front().data : rand();
    core->data_rvalid_i = !loads.empty() && loads.front().time <= time;
    core->data_rdata_i = core->data_rvalid_i ? loads.front().data : rand();
    core->instr_gnt_i = rand() % 3 != 0;
    core->data_gnt_i = rand() % 3 != 0;
    if (toggling && rand() % 25 == 0) timer = !timer;
    if (change_at && time >= change_at) {
      level = next_level;
      change_at = 0;
    }
    core->irq_i = level | (toggling && timer ? 0x80 : 0);
    core->eval();

    const bool fetch = core->rst_ni && core->instr_req_o && core->instr_gnt_i;
    const bool access = core->rst_ni && core->data_req_o && core->data_gnt_i;
    const uint32_t fetch_address = core->instr_addr_o, address = core->data_addr_o, data = core->data_wdata_o;
    const int store = core->data_we_o, bytes = core->data_be_o;
    if (core->instr_rvalid_i) fetches.pop_front();
    if (core->data_rvalid_i) loads.pop_front();
    if (fetch) {
      const uint32_t word = memory[(fetch_address >> 2) & 4095];
      fetches.push_back({word, time + 1 + rand() % latency});
    }
    if (access) {
      uint32_t& word = memory[(address >> 2) & 4095];
      loads.push_back({word, time + 1 + rand() % latency});
      if (store) {
        for (int i = 0; i < 4; i++) {
          const uint32_t mask = 0xffu << 8 * i;
          if (bytes >> i & 1) word = (word & ~mask) | (data & mask);
        }
        printf("%x %x %x\n", address, bytes, data);
        last_store = time;
        if (++stores > 20000) {
          puts("LIMIT");
          return 0;
        }
        if (address == 0x7f0) level = data;
        if (address == 0x7f4) {
          next_level = data;
          change_at = time + 600;
        }
        if (address == 0x7f8) {
          toggling = data;
          timer = false;
        }
        if (address == 0x7fc) {
          puts("END");
          return 0;
        }
      }
    }
    core->clk_i = 1;
    core->eval();
    core->clk_i = 0;
    core->eval();
    if (time - last_store > 400000) {
      puts("HANG");
      return 0;
    }
  }
  puts("LIMIT");
  return 0;
}
