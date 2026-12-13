import 'package:flutter_gpu_shaders/build.dart';
import 'package:hooks/hooks.dart';

void main(final List<String> args) async {
  await build(args, (final input, final output) async {
    await buildShaderBundleJson(
      buildInput: input,
      buildOutput: output,
      manifestFileName: 'hook/galaxy.shaderbundle.json',
      glesLanguageVersion: 300,
    );
  });
}
