import 'package:flutter_gpu_shaders/build.dart';
import 'package:hooks/hooks.dart';

void main(final List<String> args) async {
  await build(args, (final input, final output) async {
    output.dependencies.add(input.packageRoot.resolve('assets/surface.glsl'));
    output.dependencies.add(input.packageRoot.resolve('assets/jet.glsl'));
    output.dependencies.add(input.packageRoot.resolve('assets/accretion.glsl'));
    output.dependencies.add(
      input.packageRoot.resolve('assets/scene_inputs.glsl'),
    );
    await buildShaderBundleJson(
      buildInput: input,
      buildOutput: output,
      manifestFileName: 'hook/galaxy.shaderbundle.json',
      glesLanguageVersion: 300,
    );
    await buildShaderBundleJson(
      buildInput: input,
      buildOutput: output,
      manifestFileName: 'hook/orrery.shaderbundle.json',
      includeDirectories: [input.packageRoot.resolve('assets/')],
      glesLanguageVersion: 300,
    );
  });
}
