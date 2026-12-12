# Project Proposal: RISC-V Based Cache & Virtual Memory Simulator

## 1. Problem Statement
Cache hierarchies, Translation Lookaside Buffers (TLBs), and virtual-to-physical address translation are central to modern processor performance, yet remain abstract when studied only through textbook formulas. A lightweight simulator written directly in RISC-V RV32I assembly—paired with a clear visual interface—makes every tag match, conflict miss, replacement decision, TLB hit, and page fault observable step by step.

## 2. Objectives
1. Implement virtual-to-physical address translation, TLB lookup, page-fault handling, and multi-organization cache simulation in **RISC-V RV32I assembly** using RARS.
2. Support **Direct-Mapped**, **2-Way Set-Associative**, and **Fully Associative** caches with **FIFO** and **LRU** replacement policies.
3. Export machine-readable CSV summaries, per-request event logs, and final hardware-table snapshots directly from assembly.
4. Build a Python presentation interface that displays KPI metrics, hardware tables, an interactive request pipeline, and Phase 15 comparison charts without duplicating simulation logic.

## 3. Scope and Limitations
- Models an educational 32-bit byte-addressed memory hierarchy rather than a full pipelined CPU or OS kernel MMU.
- AMAT values are analytical estimates derived from configured cycle assumptions (1-cycle cache hit, 20-cycle cache miss penalty, 10-cycle page-table walk, 100-cycle page-fault penalty), not physical silicon timings.
