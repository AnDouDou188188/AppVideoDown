// ProcessingRing —— 移植自 BeautyMe 的过渡圆环，支持倒计时/读秒。
//   Canvas 渐变圆环 + 呼吸氛围光 + 旋转光弧 + 高光点 + 中央秒数。
//   countdownFrom > 0：从该秒数倒计时到 0，圆环随之收束，结束时回调 onDone。
//   countdownFrom <= 0：圆环渐近填充 + 中央显示已用秒数（读秒）。
@Component
export struct ProcessingRing {
  @Prop label: string = '处理中';
  @Prop countdownFrom: number = -1;
  onDone: () => void = (): void => {};
  private ctx: CanvasRenderingContext2D =
    new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private timer: number = -1;
  private frame: number = 0;
  private orbit: number = 0;
  private elapsedMs: number = 0;
  private pct: number = 4;
  private secs: number = 0;
  private done: boolean = false;

  aboutToAppear(): void {
    this.orbit = Math.random() * Math.PI * 2;
    this.pct = this.countdownFrom > 0 ? 100 : 4;
    this.timer = setInterval((): void => {
      this.tick();
    }, 50);
  }

  aboutToDisappear(): void {
    if (this.timer >= 0) {
      clearInterval(this.timer);
      this.timer = -1;
    }
  }

  private tick(): void {
    this.frame++;
    this.elapsedMs += 50;
    if (this.countdownFrom > 0) {
      let totalMs: number = this.countdownFrom * 1000;
      let remain: number = totalMs - this.elapsedMs;
      if (remain < 0) {
        remain = 0;
      }
      this.pct = remain / totalMs * 100;
      this.secs = Math.ceil(remain / 1000);
      if (remain <= 0 && !this.done) {
        this.done = true;
        this.onDone();
      }
    } else {
      if (this.pct < 98) {
        let gap: number = 98 - this.pct;
        this.pct = this.pct + gap * 0.018 + (gap < 6 ? 0.03 : 0.10);
        if (this.pct > 98) {
          this.pct = 98;
        }
      }
      this.secs = Math.floor(this.elapsedMs / 1000);
    }
    this.draw();
  }

  private mix(c1: number[], c2: number[], t: number): string {
    let r: number = Math.round(c1[0] + (c2[0] - c1[0]) * t);
    let g: number = Math.round(c1[1] + (c2[1] - c1[1]) * t);
    let b: number = Math.round(c1[2] + (c2[2] - c1[2]) * t);
    return `rgb(${r},${g},${b})`;
  }

  private ringColor(t: number): string {
    if (t < 0.55) {
      return this.mix([99, 230, 255], [140, 123, 255], t / 0.55);
    }
    return this.mix([140, 123, 255], [255, 111, 184], (t - 0.55) / 0.45);
  }

  private drawAmbient(cx: number, cy: number, R: number): void {
    let pulse: number = 0.86 + 0.14 * Math.sin(this.frame * 0.10);
    let g = this.ctx.createRadialGradient(cx, cy, R * 0.2, cx, cy, R * 2.1 * pulse);
    g.addColorStop(0, 'rgba(255,111,184,0.16)');
    g.addColorStop(0.45, 'rgba(140,123,255,0.10)');
    g.addColorStop(1, 'rgba(99,230,255,0.0)');
    this.ctx.fillStyle = g;
    this.ctx.beginPath();
    this.ctx.arc(cx, cy, R * 2.1 * pulse, 0, Math.PI * 2);
    this.ctx.fill();

    let a0: number = this.orbit + this.frame * 0.010;
    for (let i = 0; i < 3; i++) {
      let a: number = a0 + i * (Math.PI * 2 / 3);
      this.ctx.strokeStyle = i === 0 ? 'rgba(255,143,177,0.20)' : 'rgba(140,200,255,0.14)';
      this.ctx.lineWidth = 1.2;
      this.ctx.beginPath();
      this.ctx.arc(cx, cy, R + 16, a, a + 0.55);
      this.ctx.stroke();
    }
  }

  private draw(): void {
    let w: number = this.ctx.width;
    let h: number = this.ctx.height;
    if (w <= 0 || h <= 0) {
      return;
    }
    this.ctx.clearRect(0, 0, w, h);
    let cx: number = w / 2;
    let cy: number = h / 2;
    let R: number = Math.min(w, h) * 0.30;
    let lw: number = Math.max(5, R * 0.075);

    this.drawAmbient(cx, cy, R);

    this.ctx.strokeStyle = 'rgba(255,255,255,0.12)';
    this.ctx.lineWidth = lw;
    this.ctx.beginPath();
    this.ctx.arc(cx, cy, R, 0, Math.PI * 2);
    this.ctx.stroke();

    let start: number = -Math.PI / 2;
    let sweep: number = Math.PI * 2 * this.pct / 100;
    let seg: number = 140;
    this.ctx.lineWidth = lw;
    this.ctx.lineCap = 'round';
    for (let i = 0; i < seg; i++) {
      let t0: number = i / seg;
      let t1: number = (i + 1) / seg;
      this.ctx.strokeStyle = this.ringColor(t0);
      this.ctx.beginPath();
      this.ctx.arc(cx, cy, R, start + sweep * t0, start + sweep * t1 + 0.006);
      this.ctx.stroke();
    }

    let ang: number = start + sweep;
    let px: number = cx + Math.cos(ang) * R;
    let py: number = cy + Math.sin(ang) * R;
    let glow = this.ctx.createRadialGradient(px, py, 0, px, py, lw * 2.6);
    glow.addColorStop(0, 'rgba(255,255,255,0.95)');
    glow.addColorStop(0.35, 'rgba(255,143,177,0.75)');
    glow.addColorStop(1, 'rgba(255,111,184,0)');
    this.ctx.fillStyle = glow;
    this.ctx.beginPath();
    this.ctx.arc(px, py, lw * 2.6, 0, Math.PI * 2);
    this.ctx.fill();
    this.ctx.fillStyle = '#FFFFFF';
    this.ctx.beginPath();
    this.ctx.arc(px, py, lw * 0.42, 0, Math.PI * 2);
    this.ctx.fill();

    this.ctx.textAlign = 'center';
    this.ctx.textBaseline = 'middle';
    this.ctx.fillStyle = 'rgba(255,255,255,0.97)';
    this.ctx.font = `bold ${Math.round(R * 0.62)}px sans-serif`;
    this.ctx.fillText(`${this.secs}`, cx, cy - R * 0.10);
    this.ctx.fillStyle = 'rgba(255,255,255,0.62)';
    this.ctx.font = `${Math.round(R * 0.16)}px sans-serif`;
    this.ctx.fillText('秒', cx, cy + R * 0.26);
    this.ctx.fillStyle = 'rgba(255,255,255,0.82)';
    this.ctx.font = `${Math.round(R * 0.17)}px sans-serif`;
    this.ctx.fillText(this.label, cx, cy + R * 0.55);
  }

  build() {
    Canvas(this.ctx)
      .width(220)
      .height(220)
      .onReady(() => {
        this.draw();
      })
      .hitTestBehavior(HitTestMode.None)
  }
}
