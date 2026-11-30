{
  config,
  lib,
  pkgs,
  upstreamSources,
  ...
}:
let
  cfg = config.coding.harness;
  configDir = ../../../home/config;
  sourceFile = source: {
    inherit source;
    force = cfg.forceFiles;
  };
  sourceDir = source: {
    inherit source;
    recursive = true;
    force = cfg.forceFiles;
  };

  agentRuleFiles = [
    ".agents/AGENTS.md"
    ".pi/agent/AGENTS.md"
  ];

  guideRoots = [
    ".agents/guides"
  ];

  agentSkillRoot = ".agents/skills";
  hermesSkillRoot = ".hermes/skills/personal";

  publicLlmRoot = "${configDir}/llm";
  skillTools = pkgs.local.skill-tools;
  nativeSkillScripts = {
    audiobook-library-import = [
      "qbittorrent-inventory"
      "source-target-duplicate-check"
      "libation-inventory"
    ];
    design-workflow = [ "contrast" ];
    youtube-extract = [ "youtube-extract" ];
    pi-token-mitm = [ "pi-token-report" ];
  };
  overlay = cfg.skillOverlay;
  llmRoots = lib.optional (overlay.root != null) overlay.root ++ [ publicLlmRoot ];
  resolveLlm =
    rel:
    let
      found = lib.findFirst (root: builtins.pathExists "${root}/${rel}") null llmRoots;
    in
    if found == null then throw "LLM path not found: ${rel}" else "${found}/${rel}";
  resolveSkillDir =
    name:
    let
      found = lib.findFirst (root: builtins.pathExists "${root}/skills/${name}/SKILL.md") null llmRoots;
    in
    if found == null then throw "LLM skill not found: ${name}" else "${found}/skills/${name}";

  publicCatalog = builtins.fromJSON (builtins.readFile "${publicLlmRoot}/skill-catalog.json");
  fullSkillCatalog = publicCatalog ++ overlay.catalog;
  skillCapabilities = lib.zipAttrsWith (_: lists: lib.unique (lib.concatLists lists)) [
    (import ./skill-capabilities.nix)
    overlay.capabilities
  ];
  skillEnabled =
    skill:
    builtins.all (
      capability:
      !(builtins.elem skill.name skillCapabilities.${capability}) || config.features.${capability}
    ) (builtins.attrNames skillCapabilities);
  skillCatalog = builtins.filter skillEnabled fullSkillCatalog;
  processSkillNames = map (skill: skill.name) (
    builtins.filter (skill: skill.kind == "process") skillCatalog
  );
  sharedSkillNames = map (skill: skill.name) (
    builtins.filter (skill: skill.kind == "shared") skillCatalog
  );
  hermesSharedSkillNames = map (skill: skill.name) (
    builtins.filter (skill: skill.hermes && config.features.hermes) skillCatalog
  );

  # The upstream Superpowers installation owns ~/.agents/skills/superpowers as
  # a namespace of skills. Do not replace that directory with the local meta
  # skill when deploying top-level personal skills.
  processSkillNamesForDeploy = lib.remove "superpowers" processSkillNames;

  sharedSkillReferences = lib.listToAttrs (
    map (skill: {
      inherit (skill) name;
      value = lib.mapAttrs (_: resolveLlm) skill.references;
    }) (builtins.filter (skill: skill.kind == "shared") skillCatalog)
  );

  # Private rules retain domain guidance, but shared approval scope has one owner.
  # Refuse unknown boundaries instead of silently dropping private instructions.
  sharedAgentRules = builtins.readFile "${publicLlmRoot}/AGENTS.md";
  approvalHeading = "### Approval scope";
  approvalParts = lib.splitString "\n\n${approvalHeading}\n\n" sharedAgentRules;
  approvalTail = lib.splitString "\n\n## Verification" (builtins.elemAt approvalParts 1);
  sharedApproval =
    if builtins.length approvalParts != 2 || builtins.length approvalTail != 2 then
      throw "Canonical AGENTS.md must contain one Approval scope block before Verification"
    else
      "${approvalHeading}\n\n${builtins.head approvalTail}";
  selectedAgentRules = builtins.readFile (resolveLlm "AGENTS.md");
  legacyApproval = builtins.filter (lib.hasPrefix "For new behaviour") (
    lib.splitString "\n\n" selectedAgentRules
  );
  # Sessions outside this repo do not load .dotfiles/AGENTS.md. Private rules
  # can omit the finish line, so keep it on every deployed copy.
  dotfilesFinishLine = "A change under `~/.dotfiles` is not finished until it is committed on master, activated with `hmswitch`, and pushed. Do that before you stop, even when this session's cwd is another repository. Leave that tree dirty only when the user explicitly said not to commit, switch, or push.";
  mergedAgentRules =
    if selectedAgentRules == sharedAgentRules then
      sharedAgentRules
    else if
      builtins.length legacyApproval != 1
      || lib.hasInfix approvalHeading selectedAgentRules
      || lib.hasInfix "An approved objective authorizes" selectedAgentRules
    then
      throw "Private AGENTS.md approval boundary changed; reconcile it with canonical Approval scope"
    else
      lib.replaceStrings [ (builtins.head legacyApproval) ] [ sharedApproval ] selectedAgentRules;
  effectiveAgentRules =
    if lib.hasInfix dotfilesFinishLine mergedAgentRules then
      mergedAgentRules
    else
      "${mergedAgentRules}\n\n${dotfilesFinishLine}\n";
  mkAgentRuleFiles = lib.genAttrs agentRuleFiles (_: {
    text = effectiveAgentRules;
    force = cfg.forceFiles;
  });
  mergedGuides = pkgs.runCommand "agent-guides" { } ''
    mkdir -p "$out"
    cp -a ${publicLlmRoot}/guides/. "$out/"
    chmod -R u+w "$out"
    ${lib.optionalString (overlay.root != null) ''cp -a ${overlay.root}/guides/. "$out/"''}
  '';
  mkGuideFiles = lib.genAttrs guideRoots (_: sourceDir mergedGuides);
  mkSkillDirectory =
    name: files:
    pkgs.runCommand name { } (
      ''
        mkdir -p "$out"
      ''
      + lib.concatMapStringsSep "\n" (
        file:
        let
          parent = builtins.dirOf file.name;
        in
        ''
          mkdir -p "$out/${parent}"
          cp -L --preserve=mode ${lib.escapeShellArg (toString file.source)} "$out/${file.name}"
        ''
      ) files
    );

  mkProcessSkillFiles = lib.listToAttrs (
    map (skill: {
      name = "${agentSkillRoot}/${skill}";
      value = sourceFile (
        mkSkillDirectory "process-skill-${skill}" [
          {
            name = "SKILL.md";
            source = resolveLlm "process-skills/${skill}/SKILL.md";
          }
        ]
      );
    }) processSkillNamesForDeploy
  );

  superpowersMetaSkillFile = {
    "${agentSkillRoot}/superpowers/SKILL.md" =
      sourceFile "${configDir}/llm/process-skills/superpowers/SKILL.md";
  };

  mkReferenceLibraryFiles = root: {
    "${root}/references" = sourceDir "${configDir}/llm/references";
  };

  localSkillReferences =
    skillDir:
    let
      referencesDir = "${skillDir}/references";
      entries = if builtins.pathExists referencesDir then builtins.readDir referencesDir else { };
    in
    lib.filterAttrs (name: type: type == "regular" && lib.hasSuffix ".md" name) entries;

  localSkillScripts =
    skillDir:
    let
      scriptsDir = "${skillDir}/scripts";
      entries = if builtins.pathExists scriptsDir then builtins.readDir scriptsDir else { };
    in
    lib.filterAttrs (_: type: type == "regular") entries;

  sharedSkillFiles =
    skill:
    let
      skillDir = resolveSkillDir skill;
      nativeScripts =
        if skillDir == "${publicLlmRoot}/skills/${skill}" then nativeSkillScripts.${skill} or [ ] else [ ];
    in
    [
      {
        name = "SKILL.md";
        source = "${skillDir}/SKILL.md";
      }
    ]
    ++ lib.optional (builtins.pathExists "${skillDir}/agents/openai.yaml") {
      name = "agents/openai.yaml";
      source = "${skillDir}/agents/openai.yaml";
    }
    ++ lib.mapAttrsToList (referenceName: _: {
      name = "references/${referenceName}";
      source = "${skillDir}/references/${referenceName}";
    }) (localSkillReferences skillDir)
    ++ lib.mapAttrsToList (scriptName: _: {
      name = "scripts/${scriptName}";
      source = "${skillDir}/scripts/${scriptName}";
    }) (localSkillScripts skillDir)
    ++ map (scriptName: {
      name = "scripts/${scriptName}";
      source = "${skillTools}/bin/${scriptName}";
    }) nativeScripts
    ++ lib.mapAttrsToList (referenceName: referenceSource: {
      name = "references/${referenceName}";
      source = referenceSource;
    }) sharedSkillReferences.${skill};

  # Directory aliases must resolve to the same store path so Pi can dedupe
  # symlink skills instead of reporting a name collision.
  skillDirectoryAliases = lib.filterAttrs (_: target: builtins.elem target sharedSkillNames) {
    microsoft-login = "outlook-login";
  };
  deployedSharedSkillNames = builtins.filter (
    skill: !builtins.hasAttr skill skillDirectoryAliases
  ) sharedSkillNames;
  mkSharedSkillSources = lib.genAttrs deployedSharedSkillNames (
    skill:
    let
      localSkill = mkSkillDirectory "shared-skill-${skill}" (sharedSkillFiles skill);
    in
    if skill == "inference-optimisation" then
      pkgs.runCommand "shared-skill-${skill}-upstream" { } ''
        cp -r ${upstreamSources.inferenceOptimisationSkill}/skills/inference-optimisation "$out"
        chmod u+w "$out"
        mv "$out/SKILL.md" "$out/UPSTREAM.md"
        cp ${localSkill}/SKILL.md "$out/SKILL.md"
        cp ${upstreamSources.inferenceOptimisationSkill}/LICENSE "$out/LICENSE"
      ''
    else
      localSkill
  );
  mkSharedSkillFiles = lib.listToAttrs (
    (map (skill: {
      name = "${agentSkillRoot}/${skill}";
      value = sourceFile mkSharedSkillSources.${skill};
    }) deployedSharedSkillNames)
    ++ lib.mapAttrsToList (alias: target: {
      name = "${agentSkillRoot}/${alias}";
      value = sourceFile mkSharedSkillSources.${target};
    }) skillDirectoryAliases
  );

  mkHermesSharedSkillFiles = lib.listToAttrs (
    map (skill: {
      name = "${hermesSkillRoot}/${skill}";
      value = sourceFile (mkSkillDirectory "hermes-shared-skill-${skill}" (sharedSkillFiles skill));
    }) hermesSharedSkillNames
  );
in
{
  options.coding.harness = {
    forceFiles = lib.mkEnableOption "replacement of existing harness files when activating Home Manager";
    skillOverlay = {
      root = lib.mkOption {
        type = lib.types.nullOr lib.types.path;
        default = null;
        description = "Root of the optional overlay of skills, rules, and guides.";
      };
      catalog = lib.mkOption {
        type = lib.types.listOf lib.types.attrs;
        default = [ ];
        description = "Skill catalogue entries to append to the shared catalogue.";
      };
      capabilities = lib.mkOption {
        type = lib.types.attrsOf (lib.types.listOf lib.types.str);
        default = { };
        description = "Additional skill names, grouped by the features they require.";
      };
    };
    managedSkillDirectories = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      readOnly = true;
      internal = true;
      description = "Skill directory names eligible for the agent skill migration.";
    };
  };

  config.coding.harness.managedSkillDirectories = sharedSkillNames ++ processSkillNamesForDeploy;

  config.home.file =
    mkAgentRuleFiles
    // {
      ".config/opencode/AGENTS.md" = {
        text = effectiveAgentRules + "\n\n" + builtins.readFile "${configDir}/opencode/addendum.md";
        force = cfg.forceFiles;
      };
    }
    // mkGuideFiles
    // mkSharedSkillFiles
    // mkHermesSharedSkillFiles
    // mkProcessSkillFiles
    // superpowersMetaSkillFile
    // mkReferenceLibraryFiles ".agents";

}
