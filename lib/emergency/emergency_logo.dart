import 'package:edna/emergency/emergency_services.dart';
import 'package:edna/network/remote_image_provider.dart';
import 'package:material_ui/material_ui.dart';

/// The logo of [service], decoded no larger than shown (at up to 3x). See
/// [EmergencyService.logoImage].
ImageProvider emergencyLogo(final EmergencyService service) =>
    remoteImageProvider(service.logoImage, width: 360);
