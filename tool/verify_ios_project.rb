require 'xcodeproj'

project = Xcodeproj::Project.open('ios/Runner.xcodeproj')
runner = project.targets.find { |target| target.name == 'Runner' }
widget = project.targets.find { |target| target.name == 'PhraseWidget' }
abort 'Missing app/widget target' unless runner && widget
abort 'Missing widget dependency' unless runner.dependencies.any? { |d| d.target == widget }
embed = runner.copy_files_build_phases.find { |p| p.name == 'Embed App Extensions' }
abort 'Widget is not embedded in the app' unless embed&.files&.any? { |f| f.file_ref == widget.product_reference }
abort 'Widget must be embedded in PlugIns' unless embed.dst_subfolder_spec == '13'
sources = widget.source_build_phase.files.map { |file| file.file_ref.path }
%w[PhraseWidget/PhraseWidget.swift PhraseWidget/WidgetPayload.swift].each do |source|
  abort "Missing widget source #{source}" unless sources.include?(source)
end
[runner, widget].each do |target|
  target.build_configurations.each do |configuration|
    abort "Missing entitlements: #{target.name}" unless configuration.build_settings['CODE_SIGN_ENTITLEMENTS']
    abort "Deployment target too low: #{target.name}" unless configuration.build_settings['IPHONEOS_DEPLOYMENT_TARGET'].to_f >= 16
  end
end
puts 'Xcode project checks passed: target, sources, embedding, entitlements and deployment target.'
