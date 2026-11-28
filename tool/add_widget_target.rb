# מוסיף ל-Runner.xcodeproj את יעד הווידג׳ט CalioWidget (WidgetKit). אידמפוטנטי.
# רץ ב-CI על macOS לפני flutter build ios (xcodeproj מגיע עם CocoaPods).
require 'xcodeproj'

project_path = File.join(__dir__, '..', 'ios', 'Runner.xcodeproj')
project = Xcodeproj::Project.open(project_path)
if project.targets.any? { |t| t.name == 'CalioWidget' }
  puts 'CalioWidget target exists'
  exit 0
end

app = project.targets.find { |t| t.name == 'Runner' }
widget = project.new_target(:app_extension, 'CalioWidget', :ios, '17.0')

group = project.main_group.find_subpath('CalioWidget', true)
group.set_source_tree('<group>')
group.set_path('CalioWidget')
swift = group.new_reference('CalioWidget.swift')
group.new_reference('Info.plist')
widget.add_file_references([swift])
widget.add_system_framework(%w[WidgetKit SwiftUI])

widget.build_configurations.each do |c|
  s = c.build_settings
  s['PRODUCT_BUNDLE_IDENTIFIER'] = 'com.eliorsasi.calio.widget'
  s['PRODUCT_NAME'] = '$(TARGET_NAME)'
  s['INFOPLIST_FILE'] = 'CalioWidget/Info.plist'
  s['GENERATE_INFOPLIST_FILE'] = 'NO'
  s['SWIFT_VERSION'] = '5.0'
  s['IPHONEOS_DEPLOYMENT_TARGET'] = '17.0'
  s['TARGETED_DEVICE_FAMILY'] = '1,2'
  s['SKIP_INSTALL'] = 'YES'
  s['MARKETING_VERSION'] = '1.0'
  s['CURRENT_PROJECT_VERSION'] = '1'
  s['LD_RUNPATH_SEARCH_PATHS'] = ['$(inherited)', '@executable_path/Frameworks', '@executable_path/../../Frameworks']
  s['ASSETCATALOG_COMPILER_WIDGET_BACKGROUND_COLOR_NAME'] = ''
end

app.add_dependency(widget)
embed = app.new_copy_files_build_phase('Embed Foundation Extensions')
embed.dst_subfolder_spec = '13' # PlugIns
bf = embed.add_file_reference(widget.product_reference)
bf.settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }

# מניעת מחזור תלויות עם שלב "Thin Binary" של Flutter: ההטמעה לפני סקריפטי ה-shell.
phases = app.build_phases
phases.delete(embed)
first_script = phases.index { |p| p.is_a?(Xcodeproj::Project::Object::PBXShellScriptBuildPhase) && p.name.to_s.include?('Thin Binary') }
first_script ||= phases.length
phases.insert(first_script, embed)

project.save
puts 'CalioWidget target added'
