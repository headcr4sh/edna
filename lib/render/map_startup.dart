import 'dart:async';

import 'package:edna/app_settings.dart';
import 'package:edna/galaxy_map/view/surface.dart';
import 'package:edna/render/map_gpu.dart';
import 'package:edna/system_map/orrery_scene.dart';

void prepareMaps(OrreryAA aa) {
  unawaited(OrreryRenderer.prepareDevice(aa));
  unawaited(MapGpu.prepare('galaxy', galaxyPrograms.values));
}
