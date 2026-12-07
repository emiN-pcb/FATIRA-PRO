import 'package:flutter/material.dart';

import '../models/models.dart';

/// 60-120 FPS kasmayan (Android + Windows + iOS Web) Liquid Glass arka planı
class LiquidGlassBackground extends StatelessWidget {
  final Widget child;
  const LiquidGlassBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Stack(
        children: [
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF050B18), Color(0xFF0B1C38), Color(0xFF071326)],
              ),
            ),
          ),
          Positioned(
            top: -120,
            left: -90,
            child: _AmbientOrb(color: kCyanGlow.withOpacity(0.16), size: 380),
          ),
          Positioned(
            top: 150,
            right: -110,
            child: _AmbientOrb(color: kGold.withOpacity(0.12), size: 400),
          ),
          Positioned(
            bottom: -130,
            left: 30,
            child: _AmbientOrb(color: kEmerald.withOpacity(0.14), size: 360),
          ),
          child,
        ],
      ),
    );
  }
}

class _AmbientOrb extends StatelessWidget {
  final Color color;
  final double size;
  const _AmbientOrb({required this.color, required this.size});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color, color.withOpacity(0.0)],
            stops: const [0.0, 0.72],
          ),
        ),
      ),
    );
  }
}

/// Tüm platformlarda (Android, Windows, iOS Web) sıfır kasma ile çalışan Liquid Glass kart
class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final double borderRadius;
  final Color? tint;
  final Color? borderColor;

  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin,
    this.borderRadius = 20,
    this.tint,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            (tint ?? Colors.white).withOpacity(0.14),
            (tint ?? const Color(0xFF0E203E)).withOpacity(0.58),
          ],
        ),
        border: Border.all(
          color: (borderColor ?? Colors.white).withOpacity(0.22),
          width: 1.05,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.20),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: child,
    );
  }
}

class FatiraLogoText extends StatelessWidget {
  final double fontSize;
  const FatiraLogoText({super.key, this.fontSize = 22});

  @override
  Widget build(BuildContext context) {
    return RichText(
      text: TextSpan(
        style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w900, letterSpacing: 1.5),
        children: const [
          TextSpan(text: 'FA', style: TextStyle(color: Colors.white)),
          TextSpan(text: 'TIR', style: TextStyle(color: kGold)),
          TextSpan(text: 'A', style: TextStyle(color: Colors.white)),
        ],
      ),
    );
  }
}

class GlassKpiTile extends StatelessWidget {
  final String label;
  final String value;
  final Color accent;
  final IconData icon;

  const GlassKpiTile({super.key, required this.label, required this.value, required this.accent, required this.icon});

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      borderRadius: 18,
      tint: accent,
      borderColor: accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white.withOpacity(0.85)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Colors.white)),
          ),
        ],
      ),
    );
  }
}

class GlassBarChart extends StatelessWidget {
  final List<String> labels;
  final List<double> faturalar;
  final List<double> odemeler;
  final List<double> giderler;

  const GlassBarChart({
    super.key,
    required this.labels,
    required this.faturalar,
    required this.odemeler,
    required this.giderler,
  });

  @override
  Widget build(BuildContext context) {
    double maxVal = 1;
    for (int i = 0; i < labels.length; i++) {
      if (faturalar[i] > maxVal) maxVal = faturalar[i];
      if (odemeler[i] > maxVal) maxVal = odemeler[i];
      if (giderler[i] > maxVal) maxVal = giderler[i];
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _dot(kCyanGlow, 'Fatura'),
            const SizedBox(width: 14),
            _dot(kEmeraldBright, 'Ödeme'),
            const SizedBox(width: 14),
            _dot(giderVurguRengi, 'Gider'),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 155,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: List.generate(labels.length, (i) {
              final fH = (faturalar[i] / maxVal) * 120;
              final oH = (odemeler[i] / maxVal) * 120;
              final gH = (giderler[i] / maxVal) * 120;
              return Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          _bar(fH, kCyanGlow),
                          const SizedBox(width: 3),
                          _bar(oH, kEmeraldBright),
                          const SizedBox(width: 3),
                          _bar(gH, giderVurguRengi),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(labels[i], style: TextStyle(color: Colors.white.withOpacity(0.75), fontSize: 11, fontWeight: FontWeight.w600)),
                  ],
                ),
              );
            }),
          ),
        ),
      ],
    );
  }

  Widget _bar(double height, Color color) => Container(
        width: 10,
        height: height < 3 ? 3 : height,
        decoration: BoxDecoration(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(5)),
          gradient: LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [color.withOpacity(0.4), color]),
        ),
      );

  Widget _dot(Color color, String text) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 10, height: 10, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
          const SizedBox(width: 5),
          Text(text, style: TextStyle(color: Colors.white.withOpacity(0.82), fontSize: 11.5, fontWeight: FontWeight.w600)),
        ],
      );
}

InputDecoration glassInputDeco(String label, {String? hint, IconData? prefixIcon, Widget? suffixIcon}) {
  return InputDecoration(
    labelText: label,
    hintText: hint,
    labelStyle: TextStyle(color: Colors.white.withOpacity(0.78), fontSize: 13),
    hintStyle: TextStyle(color: Colors.white.withOpacity(0.42), fontSize: 13),
    prefixIcon: prefixIcon != null ? Icon(prefixIcon, color: kGold, size: 20) : null,
    suffixIcon: suffixIcon,
    filled: true,
    fillColor: Colors.white.withOpacity(0.08),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: Colors.white.withOpacity(0.20)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: kGold, width: 1.5),
    ),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
  );
}
