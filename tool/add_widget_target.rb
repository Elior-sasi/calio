# מוסיף ל-Runner.xcodeproj את ההרחבות: ווידג׳ט (WidgetKit) והרחבת שיתוף. אידמפוטנטי.
# רץ ב-CI על macOS לפני flutter build ios (xcodeproj מגיע עם CocoaPods).
require 'xcodeproj'
require 'fileutils'

project_path = File.join(__dir__, '..', 'ios', 'Runner.xcodeproj')
project = Xcodeproj::Project.open(project_path)
app = project.targets.find { |t| t.name == 'Runner' }

def embed_phase(project, app)
  existing = app.copy_files_build_phases.find { |p| p.name == 'Embed Foundation Extensions' }
  return existing if existing
  embed = app.new_copy_files_build_phase('Embed Foundation Extensions')
  embed.dst_subfolder_spec = '13' # PlugIns
  # מניעת מחזור תלויות עם שלב "Thin Binary" של Flutter: ההטמעה לפני סקריפטי ה-shell.
  phases = app.build_phases
  phases.delete(embed)
  first_script = phases.index { |p| p.is_a?(Xcodeproj::Project::Object::PBXShellScriptBuildPhase) && p.name.to_s.include?('Thin Binary') }
  first_script ||= phases.length
  phases.insert(first_script, embed)
  embed
end

def add_extension(project, app, name, bundle_id, frameworks, deployment)
  if project.targets.any? { |t| t.name == name }
    puts "#{name} target exists"
    return
  end
  ext = project.new_target(:app_extension, name, :ios, deployment)
  group = project.main_group.find_subpath(name, true)
  group.set_source_tree('<group>')
  group.set_path(name)
  sources = Dir.glob(File.join(__dir__, '..', 'ios', name, '*.swift')).map { |f| group.new_reference(File.basename(f)) }
  group.new_reference('Info.plist')
  ext.add_file_references(sources)
  ext.add_system_framework(frameworks)
  ext.build_configurations.each do |c|
    s = c.build_settings
    s['PRODUCT_BUNDLE_IDENTIFIER'] = bundle_id
    s['PRODUCT_NAME'] = '$(TARGET_NAME)'
    s['INFOPLIST_FILE'] = "#{name}/Info.plist"
    s['GENERATE_INFOPLIST_FILE'] = 'NO'
    s['SWIFT_VERSION'] = '5.0'
    s['IPHONEOS_DEPLOYMENT_TARGET'] = deployment
    s['TARGETED_DEVICE_FAMILY'] = '1,2'
    s['SKIP_INSTALL'] = 'YES'
    s['MARKETING_VERSION'] = '1.0'
    s['CURRENT_PROJECT_VERSION'] = '1'
    s['LD_RUNPATH_SEARCH_PATHS'] = ['$(inherited)', '@executable_path/Frameworks', '@executable_path/../../Frameworks']
    s['ASSETCATALOG_COMPILER_WIDGET_BACKGROUND_COLOR_NAME'] = ''
    s['APPLICATION_EXTENSION_API_ONLY'] = 'YES'
  end
  # מדבקות Calio בווידג׳ט: עותק של assets/stickers (בלי גרסאות _d) כמשאבים
  if name == 'CalioWidget'
    src = File.join(__dir__, '..', 'assets', 'stickers')
    dst = File.join(__dir__, '..', 'ios', name, 'Stickers')
    FileUtils.mkdir_p(dst)
    Dir.glob(File.join(src, '*.png')).reject { |f| f.end_with?('_d.png') }.each { |f| FileUtils.cp(f, dst) }
    sg = group.new_group('Stickers', 'Stickers')
    refs = Dir.glob(File.join(dst, '*.png')).sort.map { |f| sg.new_reference(File.basename(f)) }
    ext.add_resources(refs)
  end
  app.add_dependency(ext)
  bf = embed_phase(project, app).add_file_reference(ext.product_reference)
  bf.settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }
  puts "#{name} target added"
end

# סמלי אפליקציה חלופיים (הגדרות ← אייקון האפליקציה). כלי הסמלים ב-CI דורס את
# ההגדרה ל-"AppIcon" - מחזירים אותה כאן, לפני הבנייה.
app.build_configurations.each do |c|
  c.build_settings['ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES'] = 'AppIconMiddle AppIconNeutral'
  c.build_settings['ASSETCATALOG_COMPILER_INCLUDE_ALL_APPICON_ASSETS'] = 'YES'
end

add_extension(project, app, 'CalioWidget', 'com.eliorsasi.calio.widget', %w[WidgetKit SwiftUI], '17.0')
add_extension(project, app, 'CalioShare', 'com.eliorsasi.calio.share', %w[UIKit UniformTypeIdentifiers], '17.0')
project.save
