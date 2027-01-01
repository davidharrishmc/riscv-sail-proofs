// Copyright (C) 2026 David_Harris@hmc.edu
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Each block alone, with its TileLink port, its pins and its interrupts as ports of the top module
import chisel3._
import org.chipsalliance.cde.config.{Config, Parameters}
import org.chipsalliance.diplomacy.bundlebridge._
import org.chipsalliance.diplomacy.lazymodule._
import freechips.rocketchip.diplomacy.{LazyModule => _, LazyModuleImp => _, _}
import freechips.rocketchip.interrupts._
import freechips.rocketchip.prci._
import freechips.rocketchip.tilelink._
import freechips.rocketchip.devices.tilelink._
import sifive.blocks.devices.gpio._
import sifive.blocks.devices.pwm._
import sifive.blocks.devices.spi._

object Bus { // one access at a time, of 1, 2 or 4 bytes
  def client()(implicit p: Parameters) = TLClientNode(Seq(TLMasterPortParameters.v1(Seq(TLMasterParameters.v1("bus")))))
}

class SpiTop(c: SPIParams)(implicit p: Parameters) extends LazyModule {
  val bus = Bus.client()
  val dut = LazyModule(new TLSPI(4, c))
  val irq = IntSinkNode(IntSinkPortSimple())
  dut.controlXing(NoCrossing) := bus
  irq := dut.intXing(NoCrossing)
  val pins = dut.ioNode.makeSink()
  lazy val module = new LazyModuleImp(this) {
    val tl = IO(Flipped(chiselTypeOf(bus.out.head._1)));         bus.out.head._1 <> tl
    val interrupt = IO(Output(Bool()));                 interrupt := irq.in.head._1.head
    val port = IO(chiselTypeOf(pins.bundle));           port <> pins.bundle
  }
}
class GpioTop(c: GPIOParams)(implicit p: Parameters) extends LazyModule {
  val bus = Bus.client()
  val dut = LazyModule(new TLGPIO(4, c))
  val irq = IntSinkNode(IntSinkPortSimple())
  dut.controlXing(NoCrossing) := bus
  irq := dut.intXing(NoCrossing)
  val pins = dut.ioNode.makeSink()
  val iof  = dut.iofNode.get.makeSink()
  lazy val module = new LazyModuleImp(this) {
    val tl = IO(Flipped(chiselTypeOf(bus.out.head._1)));         bus.out.head._1 <> tl
    val interrupt = IO(Output(Vec(irq.in.head._1.size, Bool()))); interrupt := irq.in.head._1
    val port = IO(chiselTypeOf(pins.bundle));           port <> pins.bundle
    val functions = IO(chiselTypeOf(iof.bundle));       functions <> iof.bundle
  }
}
class PwmTop(c: PWMParams)(implicit p: Parameters) extends LazyModule {
  val bus = Bus.client()
  val dut = LazyModule(new TLPWM(4, c))
  val irq = IntSinkNode(IntSinkPortSimple())
  dut.controlXing(NoCrossing) := bus
  irq := dut.intXing(NoCrossing)
  val pins = dut.ioNode.makeSink()
  lazy val module = new LazyModuleImp(this) {
    val tl = IO(Flipped(chiselTypeOf(bus.out.head._1)));         bus.out.head._1 <> tl
    val interrupt = IO(Output(Vec(irq.in.head._1.size, Bool()))); interrupt := irq.in.head._1
    val port = IO(chiselTypeOf(pins.bundle));           port <> pins.bundle
  }
}
class PlicTop(c: PLICParams, sources: Int)(implicit p: Parameters) extends LazyModule with freechips.rocketchip.resources.BindingScope {
  val bus = Bus.client()
  val dut = LazyModule(new TLPLIC(c, 4))
  val devices = IntSourceNode(IntSourcePortSimple(num = sources))
  val contexts = Seq.fill(2)(IntSinkNode(IntSinkPortSimple()))
  dut.node := bus
  dut.intnode := devices
  contexts.foreach(_ := dut.intnode)
  lazy val module = new LazyModuleImp(this) {
    val tl = IO(Flipped(chiselTypeOf(bus.out.head._1)));         bus.out.head._1 <> tl
    val request = IO(Input(Vec(sources, Bool())));      devices.out.head._1 := request
    val pending = IO(Output(Vec(2, Bool())));            (pending zip contexts).foreach { case (n, c) => n := c.in.head._1.head }
  }
}

object Generate extends App {
  val out = args(0)
  implicit val p: Parameters = new Config((_, _, _) => { case MonitorsEnabled => false })
  def emit(name: String, top: => LazyModule) = circt.stage.ChiselStage.emitSystemVerilogFile(LazyModule(top).module.asInstanceOf[RawModule],
    Array("--target-dir", s"$out/$name"), Array("--disable-all-randomization", "--strip-debug-info", "--lowering-options=disallowLocalVariables,disallowPackedArrays"))
  // the same sizes as in Wally: 4 chip selects, 8 entries.  The FU540 manual has no register sampledel, so its reset value is 0 here
  emit("spi",  new SpiTop(SPIParams(rAddress = 0x10040000, csWidth = 4, defaultSampleDel = 0)))
  emit("gpio", new GpioTop(GPIOParams(address = 0x10060000, width = 32, includeIOF = true)))
  emit("pwm",  new PwmTop(PWMParams(address = 0x10020000)))
  emit("plic", new PlicTop(PLICParams(baseAddress = 0x0C000000, maxHarts = 2), 14))                  // 14 sources, 2 contexts
}
