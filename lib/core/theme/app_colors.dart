import 'package:flutter/material.dart';

/// Paleta de colores unificada con REPARTO-Dashboard (Cero tonos azules o azules obscuros)
class RepartoColors {
  // Brand Colors - Naranja-Rojo (#F7340C) y Negro/Neutro (#000000 / #111111) Oficiales
  static const Color primaryOrange = Color(0xFFF7340C);
  static const Color primaryOrangeHover = Color(0xFFE12600);
  static const Color primaryOrangeGradientStart = Color(0xFFFF542E);
  static const Color primaryOrangeGradientEnd = Color(0xFFE12600);
  static const Color primaryOrangeLight = Color(0x1AF7340C);
  static const Color primaryOrangeGlow = Color(0x59F7340C);
  static const Color primaryRed = Color(0xFFF7340C);
  static const Color primaryRedHover = Color(0xFFE12600);
  static const Color primaryRedLight = Color(0x1AF7340C);
  static const Color primaryRedGlow = Color(0x59F7340C);
  static const Color deepBlack = Color(0xFF111111);
  static const Color slateInk = Color(0xFF171717);
  static const Color solidBlack = Color(0xFF000000);

  // Dark Aura Blur System ("Container Blur con Negro")
  static const Color darkAuraTop = Color(0xFF0A0A0A);
  static const Color darkAuraBase = Color(0xFF270B03);
  static const Color darkAuraMid = Color(0xFF3D1204);
  static const Color darkAuraWarm = Color(0xFF571B06);
  static const Color darkGlassOverlay = Color(0xD9121212);

  // Dark Theme (Neutros puros, sin azul)
  static const Color darkBg = Color(0xFF0A0A0A);
  static const Color darkBgSecondary = Color(0xFF141414);
  static const Color darkCard = Color(0xFF161616);
  static const Color darkCardElevated = Color(0xFF1F1F1F);
  static const Color darkBorder = Color(0x1AFFFFFF); // 10% white
  static const Color darkBorderActive = Color(0x4DF7340C);
  static const Color darkTextPrimary = Color(0xFFFFFFFF);
  static const Color darkTextSecondary = Color(0xFFA3A3A3);
  static const Color darkTextMuted = Color(0xFF737373);

  // Light Theme (Canvas Neutral 50 #FAFAFA + Pure White Cards #FFFFFF)
  static const Color lightBg = Color(0xFFFAFAFA);
  static const Color lightCard = Color(0xFFFFFFFF);
  static const Color lightCardElevated = Color(0xFFF5F5F5);
  static const Color lightBorder = Color(0xFFE5E5E5);
  static const Color lightTextPrimary = Color(0xFF000000);
  static const Color lightTextSecondary = Color(0xFF525252);
  static const Color lightTextMuted = Color(0xFF737373);

  // Order & Route Statuses (Sin tonos azules, celestes ni índigos)
  static const Color statusPending = Color(0xFFF59E0B); // Amber
  static const Color statusPendingBg = Color(0x1AF59E0B);
  static const Color statusPreparing = Color(0xFFFB923C); // Orange
  static const Color statusPreparingBg = Color(0x1AFB923C);
  static const Color statusReady = Color(0xFF262626); // Charcoal Ink
  static const Color statusReadyBg = Color(0x14262626);
  static const Color statusInRoute = Color(0xFFF7340C); // Brand Orange-Red
  static const Color statusInRouteBg = Color(0x1AF7340C);
  static const Color statusDelivered = Color(0xFF10B981); // Emerald Green
  static const Color statusDeliveredBg = Color(0x1A10B981);
  static const Color statusCanceled = Color(0xFFDC2626); // Danger Red
  static const Color statusCanceledBg = Color(0x1ADC2626);

  // Accents & Badges (Sin tonos azules)
  static const Color accentCyan = Color(0xFFF7340C);
  static const Color accentPurple = Color(0xFF262626);
  static const Color mapLine = Color(0xFFF7340C);
  static const Color mapWaypoint = Color(0xFF10B981);
}
