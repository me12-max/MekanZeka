import 'app_localizations.dart';

class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([super.localeName = 'en']);

  @override
  String get accountCancel => 'Cancel';
  @override
  String get accountGithub => 'GitHub account';
  @override
  String get accountGoogle => 'Google account';
  @override
  String get accountGuestMode => 'Guest mode — identity is not saved';
  @override
  String get accountGuestName => 'Guest';
  @override
  String get accountNoSession => 'No session';
  @override
  String get accountNotSignedIn => 'Not signed in';
  @override
  String get accountSection => 'ACCOUNT';
  @override
  String get accountSignOut => 'Sign out';
  @override
  String get accountSignOutBody => 'You will be signed out. Your local workspace is not deleted.';
  @override
  String get active => 'Active';
  @override
  String get activeModel => 'Active model';
  @override
  String get activityBar => 'Activity bar';
  @override
  String get add => 'Add';
  @override
  String get addNode => 'Add node';
  @override
  String get addNodeTitle => 'Add new node';
  @override
  String get addStep => 'Add step';
  @override
  String get addressRequired => 'Address cannot be empty.';
  @override
  String get agentClarificationLabel => 'Clarification';
  @override
  String get agentDetail => 'Agent detail';
  @override
  String get agentEmpty => 'No agents yet\nStart an agent by setting an objective';
  @override
  String get agentHintMessage => 'Write a message to the agent…';
  @override
  String get agentHintObjective => 'Write a goal for the agent…';
  @override
  String get agentHintStartSession => 'Start a “New session” first';
  @override
  String get agentId => 'Agent ID';
  @override
  String get agentManagement => 'Agent management';
  @override
  String get agentNoSession => 'No agent session';
  @override
  String get agentPanelEmptyHint => 'Task context, plan and approvals appear here.';
  @override
  String get agentPrimaryHintMessage => 'Agent panel is available in the secondary sidebar.';
  @override
  String get agentPrimaryHintTitle => 'Agent';
  @override
  String get agentStarted => 'Agent started';
  @override
  String get agentSummary => 'Agent summary';
  @override
  String get agentTabApprovals => 'Approvals';
  @override
  String get agentTabChat => 'Chat';
  @override
  String get agentTabPlan => 'Plan';
  @override
  String get agentTitle => 'Agent';
  @override
  String get aiAssistant => 'AI Assistant';
  @override
  String get aiInference => 'AI inference';
  @override
  String get aiProviderSettings => 'AI Provider Settings';
  @override
  String get aiProviders => 'AI providers';
  @override
  String get aiProvidersCardBody => 'Manage Anthropic, OpenAI, Gemini, and Ollama in one place. API keys are stored securely.';
  @override
  String get aiProvidersFooter => 'Models and API keys are stored separately from operational settings (backup, audit, chrome).';
  @override
  String get aiProvidersSubtitle => 'Anthropic, OpenAI, Gemini, Ollama — required for agent plan generation';
  @override
  String get aiSettingsIntro => 'To activate a model, enter an API key (Gemini is free) or connect to an Ollama server running on your own device/network. If you connect multiple models, you choose which one is used.';
  @override
  String get aiSettingsIntroCloud => 'Enter an API key to activate a model (Gemini has a free tier), or run a local/network model.';
  @override
  String get aiSettingsIntroOllama => 'Connect to an Ollama server. If multiple models are available, you choose which one to use.';
  @override
  String get aiSettingsTitle => 'AI Settings';
  @override
  String get anchorBrokenTitle => 'Anchor found but the chain is broken';
  @override
  String get anchorInvalidDetail => 'The chain head is a 64-character hexadecimal (hex) value.';
  @override
  String get anchorInvalidTitle => 'Invalid anchor';
  @override
  String get anchorMissingTitle => 'Anchor not in the chain';
  @override
  String get anchorPasteHint => 'Paste the chain-head hash you previously copied and saved somewhere safe.';
  @override
  String get anchorVerifiedTitle => 'Anchor verified';
  @override
  String get apiKey => 'API Key';
  @override
  String get apiKeyHint => 'Enter API key';
  @override
  String get apiKeyRequired => 'API key required';
  @override
  String get apiKeyStored => '•••••••• saved — enter a new key to change';
  @override
  String get appInitFailed => 'MekanApplication failed to start.';
  @override
  String get appTitle => 'MekanZeka';
  @override
  String get apply => 'Apply';
  @override
  String get approvalDenied => 'Approval denied';
  @override
  String get approvalRejected => 'Rejected';
  @override
  String get approvalsEmptyHint => 'Appears here when a risky command is about to run.';
  @override
  String get approve => 'Approve';
  @override
  String get approved => 'Approved';
  @override
  String get askAboutAutomation => 'Ask about WASM, workflows and automation';
  @override
  String get askAgentToFix => 'Ask the agent to fix';
  @override
  String get askQuestionHint => 'Ask a question...';
  @override
  String get assignShortcutsHint => 'Assign shortcuts to commands, see conflicts';
  @override
  String get attachFile => 'Attach file';
  @override
  String get attemptLabel => 'Attempt';
  @override
  String get auditAsAgentRuns => 'Records are chained as the agent runs.';
  @override
  String get auditChainOk => 'Integrity verified';
  @override
  String get auditEmpty => 'No audit records yet';
  @override
  String get auditLoadFailed => 'Could not load audit records';
  @override
  String get auditLogs => 'Audit logs';
  @override
  String get auditLogsSubtitle => 'What the agent did; integrity verified with a hash chain';
  @override
  String get auditLogsTitle => 'Audit logs';
  @override
  String get auditNothingToVerify => 'Nothing to verify yet';
  @override
  String get auditTitle => 'Audit';
  @override
  String get awaitingApprovalGoTo => 'Awaiting approval — go to Pending Approvals';
  @override
  String get backupApiKeysExcluded => 'API keys are never included in backups.';
  @override
  String get backupCardBody => 'Backup / restore WASM modules and script cache. API keys are not included.';
  @override
  String get backupExport => 'Export backup';
  @override
  String get backupImport => 'Restore backup';
  @override
  String get backupRestore => 'Backup and restore';
  @override
  String get backupRestoreSubtitle => 'WASM modules and script cache — API keys are not included in backups';
  @override
  String get backupSaveDialog => 'Save MekanZeka backup';
  @override
  String get backupTitle => 'Backup';
  @override
  String get backupV2Note => 'MekanZeka v2 backups store real WASM binaries inside the ZIP.';
  @override
  String get bottomPanel => 'Bottom panel';
  @override
  String get builtinMode => 'Built-in mode';
  @override
  String get builtinOnlyInfo => 'This device has no real process/PTY; only built-in commands work (type help).';
  @override
  String get cancel => 'Cancel';
  @override
  String get cancelAction => 'Cancel';
  @override
  String get cancelTask => 'Cancel task';
  @override
  String get cancelTaskTitle => 'Cancel this task?';
  @override
  String get cancelTasksBody => 'Tasks will be stopped. This cannot be undone.';
  @override
  String get cancelled => 'Cancelled';
  @override
  String get capDescAiReasoning => 'Allows tools that can call the AI provider.';
  @override
  String get capDescGithubAccess => 'Reads workflow and run status and failed-step logs in GitHub Actions; triggers workflows (triggering goes to Pending Approvals). Requires a GitHub connection under Settings first.';
  @override
  String get capDescLogRead => 'Reads system logs and the logs of the agent\'s own tasks.';
  @override
  String get capDescRemoteExecution => 'Can run jobs on other nodes in the cluster.';
  @override
  String get capDescTaskExecution => 'Registers WASM modules, submits tasks, queries their status, cancels or resubmits them. Only sees agent-originated tasks; registering, submitting and resubmitting go to Pending Approvals.';
  @override
  String get capDescTerminalExecution => 'Runs commands on the device. Safe read commands (e.g. git status) run without approval; others go to Pending Approvals. Interpreters such as sh/python are always rejected.';
  @override
  String get capDescWasmExecution => 'Runs registered WASM modules / scripts.';
  @override
  String get capDescWorkflowExecution => 'Can start workflows.';
  @override
  String get capDescWorkspaceMutate => 'Renames or DELETES files and folders in the workspace. Every operation goes to Pending Approvals.';
  @override
  String get capDescWorkspaceRead => 'Reads, lists and searches files in the workspace; sees git status. Cannot leave the workspace. Reading .git contents requires separate approval.';
  @override
  String get capDescWorkspaceWrite => 'Creates files/folders in the workspace, writes and edits files. Cannot write outside the workspace or into .git.';
  @override
  String get capLabelAiReasoning => 'AI reasoning';
  @override
  String get capLabelLogRead => 'Log reading';
  @override
  String get capLabelRemoteExecution => 'Remote node';
  @override
  String get capLabelTaskExecution => 'Task queue';
  @override
  String get capLabelWasmExecution => 'WASM';
  @override
  String get capLabelWorkspaceMutate => 'File delete/move';
  @override
  String get capLabelWorkspaceRead => 'File reading';
  @override
  String get capLabelWorkspaceWrite => 'File writing';
  @override
  String get capabilities => 'Capabilities:';
  @override
  String get capabilitiesLabel => 'Capabilities:';
  @override
  String get categoryAgent => 'Agent';
  @override
  String get categoryEditor => 'Editor';
  @override
  String get categoryGeneral => 'General';
  @override
  String get categoryGit => 'Git';
  @override
  String get categoryPreferences => 'Preferences';
  @override
  String get categoryView => 'View';
  @override
  String get categoryWorkspace => 'Workspace';
  @override
  String get chainBroken => 'Chain broken';
  @override
  String get changesHeader => 'CHANGES';
  @override
  String get chooseFile => 'Choose file';
  @override
  String get clarifyTitle => 'A small clarification';
  @override
  String get clear => 'Clear';
  @override
  String get clearFilter => 'Clear filter';
  @override
  String get clearScreen => 'Clear screen';
  @override
  String get clearSearch => 'Clear search';
  @override
  String get clearSelection => 'Clear selection';
  @override
  String get clearView => 'Clear view';
  @override
  String get close => 'Close';
  @override
  String get closePanel => 'Close panel';
  @override
  String get cmdAgentNewSession => 'New Agent Session';
  @override
  String get cmdAgentStop => 'Stop Agent';
  @override
  String get cmdEditorCloseTab => 'Close Editor';
  @override
  String get cmdEditorCloseTabDesc => 'Close active tab with dirty protection (shell-owned)';
  @override
  String get cmdEditorGoToDefinition => 'Go to definition';
  @override
  String get cmdEditorGoToDefinitionDesc => 'Language server: go to the definition of the symbol under the cursor';
  @override
  String get cmdEditorNextProblem => 'Next problem';
  @override
  String get cmdEditorNextProblemDesc => 'Go to the next error/warning after the cursor in the active file';
  @override
  String get cmdEditorNextTab => 'Next Tab';
  @override
  String get cmdEditorOpenFile => 'Open File';
  @override
  String get cmdEditorPrevProblem => 'Previous problem';
  @override
  String get cmdEditorPrevProblemDesc => 'Go to the previous error/warning before the cursor in the active file';
  @override
  String get cmdEditorPreviousTab => 'Previous Tab';
  @override
  String get cmdEditorRedo => 'Redo';
  @override
  String get cmdEditorRedoDesc => 'Redo in active editor (shell-owned)';
  @override
  String get cmdEditorResetPreferences => 'Reset Editor Preferences';
  @override
  String get cmdEditorResetPreferencesDesc => 'Clear word-wrap and line-number overrides (use platform defaults)';
  @override
  String get cmdEditorSaveAll => 'Save All';
  @override
  String get cmdEditorSaveAllDesc => 'Save all dirty editors (shell-owned)';
  @override
  String get cmdEditorSaveDesc => 'Save active editor (shell-owned; conflict UI)';
  @override
  String get cmdEditorShowHover => 'Show symbol info';
  @override
  String get cmdEditorShowHoverDesc => 'Language server: info about the symbol under the cursor';
  @override
  String get cmdEditorSplit => 'Split Editor';
  @override
  String get cmdEditorToggleLineNumbers => 'Toggle Line Numbers';
  @override
  String get cmdEditorToggleLineNumbersDesc => 'Show or hide editor line numbers';
  @override
  String get cmdEditorToggleWordWrap => 'Toggle Word Wrap';
  @override
  String get cmdEditorToggleWordWrapDesc => 'Toggle soft word wrap in the editor';
  @override
  String get cmdEditorUndo => 'Undo';
  @override
  String get cmdEditorUndoDesc => 'Undo last edit in active editor (shell-owned)';
  @override
  String get cmdGitRefresh => 'Git: Refresh';
  @override
  String get cmdLspStart => 'Start language servers';
  @override
  String get cmdLspStartDesc => 'Approve and start the language servers in .yoza/lsp.json';
  @override
  String get cmdLspStop => 'Stop language servers';
  @override
  String get cmdWorkbenchCommandPaletteDesc => 'Open the command palette (shell-owned overlay)';
  @override
  String get cmdWorkbenchKeyboardShortcuts => 'Edit keyboard shortcuts';
  @override
  String get cmdWorkbenchKeyboardShortcutsDesc => 'Assign shortcuts to commands, see conflicts, reset to defaults';
  @override
  String get cmdWorkbenchOpenAgent => 'Show Agent';
  @override
  String get cmdWorkbenchOpenAudit => 'Show Audit';
  @override
  String get cmdWorkbenchOpenExplorer => 'Show Explorer';
  @override
  String get cmdWorkbenchOpenScm => 'Show Source Control';
  @override
  String get cmdWorkbenchOpenSearch => 'Show Search';
  @override
  String get cmdWorkbenchQuickOpenDesc => 'Open file by name (shell-owned overlay)';
  @override
  String get cmdWorkbenchToggleBottomNav => 'Show/hide bottom menu (mobile)';
  @override
  String get cmdWorkbenchToggleBottomNavDesc => 'Hides the bottom navigation bar on mobile to free up space for the editor';
  @override
  String get cmdWorkbenchTogglePanel => 'Toggle Bottom Panel';
  @override
  String get cmdWorkbenchToggleSecondarySidebar => 'Toggle Secondary Sidebar';
  @override
  String get cmdWorkbenchToggleSidebar => 'Toggle Primary Sidebar';
  @override
  String get cmdWorkbenchToggleTerminal => 'Toggle Terminal';
  @override
  String get cmdWorkspaceRefresh => 'Refresh Explorer';
  @override
  String get codeCopied => 'Code copied';
  @override
  String get commandHint => 'type a command (e.g. touch notes.txt)';
  @override
  String get commandPalette => 'Command Palette';
  @override
  String get commandPaletteHint => '> Type a command';
  @override
  String get commit => 'Commit';
  @override
  String get commitMessage => 'Commit message';
  @override
  String get commitMessageHint => 'Commit message';
  @override
  String get confirmCommandTitle => 'Confirm command';
  @override
  String get connectionFailed => 'Connection failed';
  @override
  String get connectionOk => 'Connection successful';
  @override
  String get constraints => 'Constraints';
  @override
  String get continued => 'Continued';
  @override
  String get copied => 'Copied';
  @override
  String get copiedToClipboard => 'Copied to clipboard.';
  @override
  String get copy => 'Copy';
  @override
  String get copyChainHead => 'Copy chain head';
  @override
  String get copyExecutionId => 'Copy execution ID';
  @override
  String get copyId => 'Copy ID';
  @override
  String get copyIdBulk => 'Copy ID';
  @override
  String get createdLabel => 'Created';
  @override
  String get currentContentWillBeReplaced => 'Current content will be replaced.';
  @override
  String get decrease => 'Decrease';
  @override
  String get defaultLabel => 'Default';
  @override
  String get delete => 'Delete';
  @override
  String get density => 'Density';
  @override
  String get densityComfortable => 'Comfortable';
  @override
  String get densityCompact => 'Compact';
  @override
  String get densityStandard => 'Standard';
  @override
  String get densitySubtitle => 'Spacing of UI elements';
  @override
  String get detectedConstraints => 'Detected constraints';
  @override
  String get dialogDismiss => 'Cancel';
  @override
  String get diffUnavailable => 'No diff: record not found, workspace is not a git repo, or the file is not tracked.';
  @override
  String get doWithAgent => 'Do it with the agent';
  @override
  String get dontSave => 'Don\'t save';
  @override
  String get edit => 'Edit';
  @override
  String get enterApiKeyFirst => 'Enter an API key first';
  @override
  String get enterCommandHint => 'Enter command…';
  @override
  String get entryPoint => 'Entry point';
  @override
  String get entrypoint => 'Entrypoint';
  @override
  String get errorBadFormat => 'Unexpected data received from the server.';
  @override
  String get errorGeneric => 'Something went wrong.';
  @override
  String get errorLabel => 'Error';
  @override
  String get errorPermissionSpawn => 'External programs cannot run on this device (permission denied). Android may restrict this.';
  @override
  String get errorTimeout => 'The operation timed out. Please try again.';
  @override
  String get eventHistory => 'Event history';
  @override
  String get executionId => 'Execution ID';
  @override
  String get executionIdCopied => 'Execution ID copied';
  @override
  String get expired => 'Expired';
  @override
  String get exportAction => 'Export';
  @override
  String get extensionsUnavailableMessage => 'Extensions view is not available in this build.';
  @override
  String get extensionsUnavailableTitle => 'Extensions';
  @override
  String get fetchModels => 'Fetch models';
  @override
  String get fetchingModels => 'Fetching…';
  @override
  String get fileChangedBody => 'This file changed after you opened it (an agent may have written to it). What should we do?';
  @override
  String get fileChangedTitle => 'File has changed';
  @override
  String get fileNotFound => 'File not found';
  @override
  String get fileReadOnly => 'File is read-only.';
  @override
  String get fileTooLargeOrBinary => 'File is too large or not text; diff/undo was not stored.';
  @override
  String get files => 'Files';
  @override
  String get filterByTaskId => 'Filter by task ID...';
  @override
  String get find => 'Find';
  @override
  String get folderEmpty => 'This folder is empty';
  @override
  String get fontSize => 'Font size';
  @override
  String get gboardTip => 'Tip: Gboard\'s toolbar above the letters can be collapsed by tapping the four-squares icon on the keyboard; it can be turned off entirely via Gboard → Preferences → "Show suggestion strip". The app cannot change this itself.';
  @override
  String get githubActionsInfo => 'For mobile builds, the agent triggers a workflow through GitHub Actions, monitors the run and reads the log of the failed step. Triggering always goes to Pending Approvals. Recommended token: "fine-grained" for a single repo, permissions: Actions (read/write) and Contents (read).';
  @override
  String get githubAllowedBranches => 'Allowed branches';
  @override
  String get githubAllowedBranchesHint => 'Workflows may only run on these branches (comma-separated)';
  @override
  String get githubCardBody => 'GitHub Actions for build and test. Token is stored securely; workflow triggers always require approval.';
  @override
  String get githubConnection => 'GitHub connection';
  @override
  String get githubConnectionSubtitle => 'Repo, token, and allowed branches — agent uses GitHub Actions for build/test';
  @override
  String get githubDismiss => 'Dismiss';
  @override
  String get githubIntro => 'For mobile builds the agent triggers GitHub Actions, watches the run, and reports failed steps.';
  @override
  String get githubRemoveConfirmBody => 'The token is removed from this device. Agent gh_* tools will no longer work.';
  @override
  String get githubRemoveConfirmTitle => 'Remove GitHub connection?';
  @override
  String get githubRemoveConnection => 'Remove connection';
  @override
  String get githubRepo => 'Repo (owner/name)';
  @override
  String get githubSaveOk => 'Saved. Token is stored in secure storage.';
  @override
  String get githubTestConnection => 'Test connection';
  @override
  String get githubTitle => 'GitHub';
  @override
  String get githubToken => 'Token';
  @override
  String get githubTokenStored => 'Saved — enter a new one to change';
  @override
  String get goToSettings => 'Settings';
  @override
  String get goToTaskList => 'Go to task list';
  @override
  String get hash64Hint => '64-character hash';
  @override
  String get healthy => 'Healthy';
  @override
  String get hide => 'Hide';
  @override
  String get hideDiff => 'Hide diff';
  @override
  String get idCopied => 'ID copied';
  @override
  String get importFromDevice => 'Import from device';
  @override
  String get importFromDeviceHint => 'Selected files are copied into this folder';
  @override
  String get increase => 'Increase';
  @override
  String get intent => 'Intent';
  @override
  String get intentNeedsClarification => 'needs clarification';
  @override
  String get invalidAnchor => 'Invalid anchor';
  @override
  String get keepLocal => 'Keep mine';
  @override
  String get keyboardShortcuts => 'Keyboard shortcuts';
  @override
  String get kindLabel => 'Type:';
  @override
  String get language => 'Language';
  @override
  String get languageSubtitle => 'Language of the app interface';
  @override
  String get leader => 'Leader';
  @override
  String get leave => 'Leave';
  @override
  String get leavingLosesChanges => 'If you leave, your changes will be lost.';
  @override
  String get legacySettings => 'Legacy settings screen';
  @override
  String get lineNumbers => 'Line numbers';
  @override
  String get listModels => 'List models';
  @override
  String get live => 'Live';
  @override
  String get loading => 'Loading…';
  @override
  String get loginGithub => 'Continue with GitHub';
  @override
  String get loginGithubUnconfigured => 'GitHub (not configured)';
  @override
  String get loginGoogle => 'Continue with Google';
  @override
  String get loginGoogleUnconfigured => 'Google (not configured)';
  @override
  String get loginGuest => 'Continue as guest';
  @override
  String get loginGuestNote => 'Guest mode has every feature; your identity is not saved.';
  @override
  String get loginOr => 'or';
  @override
  String get loginPanelSubtitle => 'Your account is kept on this device only. There is no server.';
  @override
  String get loginPanelTitle => 'Sign in to continue';
  @override
  String get loginTagline => 'Auditable AI coding agent';
  @override
  String get logsTitle => 'Logs';
  @override
  String get lspStartBody => 'This workspace (.yoza/lsp.json) wants to run the commands below. Only allow it in projects you trust.';
  @override
  String get lspStartTitle => 'Start language servers?';
  @override
  String get maxSteps => 'Max steps:';
  @override
  String get maxTokens => 'Max tokens:';
  @override
  String get memory => 'Memory';
  @override
  String get memoryUsage => 'Memory usage';
  @override
  String get menu => 'Menu';
  @override
  String get minimap => 'Minimap';
  @override
  String get minimapSubtitle => 'Code overview (experimental)';
  @override
  String get model => 'Model';
  @override
  String get modelIdOptional => 'Model ID (optional)';
  @override
  String get modelNameHint => 'Enter model name';
  @override
  String get nameHint => 'name';
  @override
  String get navAgent => 'Agent';
  @override
  String get navAudit => 'Audit';
  @override
  String get navExplorer => 'Explorer';
  @override
  String get navRunDebug => 'Run and Debug';
  @override
  String get navScm => 'Source Control';
  @override
  String get navSearch => 'Search';
  @override
  String get navSettings => 'Settings';
  @override
  String get newAgent => 'New agent';
  @override
  String get newAgentStart => 'Start new agent';
  @override
  String get newFile => 'New file';
  @override
  String get newFolder => 'New folder';
  @override
  String get newSession => 'New session';
  @override
  String get newTask => 'New task';
  @override
  String get newWorkflow => 'New workflow';
  @override
  String get next => 'Next';
  @override
  String get noActiveAiModel => 'No AI model is active';
  @override
  String get noAgentMatchesFilter => 'No agents match this filter';
  @override
  String get noAuditEventsForFilter => 'No audit events found for this filter.';
  @override
  String get noChanges => 'No changes';
  @override
  String get noChatModels => 'No chat models available for this account';
  @override
  String get noDiff => 'No diff';
  @override
  String get noEventsForExecution => 'No records for this execution.';
  @override
  String get noFolderOpen => 'No folder open';
  @override
  String get noGitRepo => 'No Git repository detected for this workspace.\nOpen a folder that is a Git repo, or initialize one externally.';
  @override
  String get noLinkedFileChanges => 'No linked file changes';
  @override
  String get noLogsYet => 'No logs yet';
  @override
  String get noMatchingCommand => 'No matching commands';
  @override
  String get noPendingApprovals => 'No pending approvals';
  @override
  String get noPermissions => 'No permissions';
  @override
  String get noProblemsInOpenFiles => 'No problems found in open files.';
  @override
  String get noRecords => 'No records';
  @override
  String get noRegisteredNodes => 'No registered nodes';
  @override
  String get noRepository => 'No repository';
  @override
  String get noSavedViews => 'No saved views yet';
  @override
  String get noWasmModules => 'No WASM modules uploaded\nStart by uploading a .wasm file';
  @override
  String get noWorkflowMatchesFilter => 'No workflows match this filter';
  @override
  String get nodeAddress => 'Node address';
  @override
  String get nodeSaved => 'Node registered';
  @override
  String get nodes => 'Nodes';
  @override
  String get notNow => 'Not now';
  @override
  String get objective => 'Objective';
  @override
  String get objectiveDefinition => 'Objective / task definition';
  @override
  String get objectiveHint => 'e.g. Analyze project files and summarize';
  @override
  String get objectiveRequired => 'Objective cannot be empty.';
  @override
  String get ok => 'OK';
  @override
  String get openAndSend => 'Open and send';
  @override
  String get openFileFromExplorer => 'Open a file from the Explorer';
  @override
  String get openInteractiveShell => 'Open interactive shell';
  @override
  String get openShell => 'Open shell';
  @override
  String get openShellAsksApproval => 'Open shell (asks for approval)';
  @override
  String get optionalAnswer => 'Your answer (optional)';
  @override
  String get outputCopied => 'Output copied';
  @override
  String get outputTruncated => 'Output was truncated to 20,000 characters.';
  @override
  String get overwrite => 'Overwrite';
  @override
  String get panelDebugConsole => 'Debug Console';
  @override
  String get panelOutput => 'Output';
  @override
  String get panelProblems => 'Problems';
  @override
  String get paste => 'Paste';
  @override
  String get paused => 'Paused';
  @override
  String get pendingApprovals => 'Pending approvals';
  @override
  String get pickWhichModelHint => 'You connected multiple models — choose which one to use.';
  @override
  String get planAnswerReady => 'Answer ready';
  @override
  String get planEmpty => 'Plan not ready yet';
  @override
  String get planNextStep => 'Planning the next step';
  @override
  String get planPreparing => 'Preparing the plan';
  @override
  String get planSteps => 'STEPS';
  @override
  String get planTaskCancelled => 'Task cancelled';
  @override
  String get planTaskFailed => 'Task failed';
  @override
  String get planned => 'Planned';
  @override
  String get plannedCapabilityLimits => 'Capability limits';
  @override
  String get plannedDefaultApproval => 'Default approval policy';
  @override
  String get plannedExcludePatterns => 'Exclude patterns';
  @override
  String get plannedFileWatcher => 'File watcher behavior';
  @override
  String get plannedSecurity => 'Security';
  @override
  String get plannedWorkspace => 'Workspace';
  @override
  String get planning => 'Planning';
  @override
  String get platformDefault => 'Platform default';
  @override
  String get previous => 'Previous';
  @override
  String get problemsTitle => 'Problems';
  @override
  String get quickOpen => 'Quick Open';
  @override
  String get realCommandLineHint => 'A real command line — use the Agent screen for natural language.';
  @override
  String get refresh => 'Refresh';
  @override
  String get register => 'Register';
  @override
  String get registerToolInfo => 'The agent calls this module by its tool name. To work, the "WASM" permission must be granted when the agent is started.';
  @override
  String get reject => 'Reject';
  @override
  String get rejectAll => 'Reject all';
  @override
  String get rejectApprovalsBody => 'The related agent steps will not run. This cannot be undone.';
  @override
  String get reload => 'Reload';
  @override
  String get reloadDiscardMine => 'Reload (my changes are lost)';
  @override
  String get remoteTitle => 'Remote';
  @override
  String get remove => 'Remove';
  @override
  String get rename => 'Rename';
  @override
  String get requiredCapabilityOff => 'Required capability is off';
  @override
  String get reset => 'Reset';
  @override
  String get resetAll => 'Reset all';
  @override
  String get resetAllShortcutsBody => 'All your customizations will be deleted.';
  @override
  String get resetAllShortcutsTitle => 'Reset all shortcuts?';
  @override
  String get resetEditorDefaults => 'Reset to platform defaults';
  @override
  String get restart => 'Restart';
  @override
  String get restartWorkflow => 'Restart';
  @override
  String get restartWorkflowAction => 'Restart';
  @override
  String get restartWorkflowsBody => 'Each starts a new run with the same steps. Workflows whose step definitions cannot be found are skipped.';
  @override
  String get restore => 'Restore';
  @override
  String get restoreConfirmTitle => 'Restore confirmation';
  @override
  String get retry => 'Retry';
  @override
  String get riskCritical => 'critical';
  @override
  String get riskHigh => 'high';
  @override
  String get riskLow => 'low';
  @override
  String get riskMedium => 'medium';
  @override
  String get riskPrefix => 'Risk: ';
  @override
  String get runAction => 'Run';
  @override
  String get runCommandBody => 'If you approve, this command runs on your device and may not be reversible.';
  @override
  String get runCommandTitle => 'Run this command?';
  @override
  String get runWorkflow => 'Run';
  @override
  String get runningLabel => 'Running';
  @override
  String get runtimeActive => 'Active';
  @override
  String get runtimeBackend => 'Backend';
  @override
  String get runtimeInfo => 'Runtime info';
  @override
  String get runtimeLogs => 'Runtime logs';
  @override
  String get runtimeNoServiceScope => 'Service scope missing';
  @override
  String get runtimeStatus => 'Status';
  @override
  String get runtimeStopped => 'Stopped';
  @override
  String get runtimeUnavailable => 'Runtime info unavailable';
  @override
  String get runtimeVersion => 'Version';
  @override
  String get runtimeWorker => 'Worker';
  @override
  String get save => 'Save';
  @override
  String get saveCurrentView => 'Save current view…';
  @override
  String get saveView => 'Save view';
  @override
  String get saveWat => 'Save WAT';
  @override
  String get savedDot => 'Saved.';
  @override
  String get savedViews => 'Saved views';
  @override
  String get saving => 'Saving…';
  @override
  String get scriptEditor => 'Script Editor';
  @override
  String get searchByFileName => 'Search by file name';
  @override
  String get searchCommandOrShortcut => 'Search for a command or shortcut';
  @override
  String get searchEmptyPrompt => 'Enter a query to search the workspace';
  @override
  String get searchError => 'Search failed';
  @override
  String get searchNoResults => 'No results';
  @override
  String get sectionAi => 'Artificial intelligence';
  @override
  String get sectionAiModel => 'AI / Model (separate)';
  @override
  String get sectionAudit => 'Audit';
  @override
  String get sectionEditor => 'Editor';
  @override
  String get sectionGithub => 'GitHub';
  @override
  String get sectionGithubLegacy => 'GitHub';
  @override
  String get sectionOperations => 'Operations';
  @override
  String get sectionPlanned => 'Planned';
  @override
  String get sectionRuntime => 'Runtime';
  @override
  String get sectionWorkbench => 'Workbench (operations)';
  @override
  String get secureBackupTitle => 'Secure and portable backup';
  @override
  String get selectAll => 'All';
  @override
  String get selectModelAfterFetch => 'Fetch models first, then select one';
  @override
  String get send => 'Send';
  @override
  String get sendAsIs => 'Send as-is';
  @override
  String get sendUnauthorized => 'Send without permission';
  @override
  String get serverAddress => 'Server address';
  @override
  String get servicesMissing => 'Services unavailable';
  @override
  String get setUp => 'Set up';
  @override
  String get settings => 'Settings';
  @override
  String get settingsIntro => 'Workbench layout applies and saves immediately. Model / provider settings are separate from operational settings.';
  @override
  String get shellOpen => 'Shell open';
  @override
  String get shortcutConflict => 'Conflict: the same shortcut is bound to multiple commands';
  @override
  String get shortcutTypeHint => 'Or type it (e.g. ctrl+alt+k)';
  @override
  String get show => 'Show';
  @override
  String get showDiff => 'Show diff';
  @override
  String get showProblems => 'Show problems';
  @override
  String get singleLineCommand => 'Single-line command';
  @override
  String get singleNodeMode => 'This device is running as a single node';
  @override
  String get skipped => 'Skipped';
  @override
  String get somethingWentWrong => 'Something went wrong';
  @override
  String get soon => 'soon';
  @override
  String get stage => 'Stage';
  @override
  String get stagedHeader => 'STAGED';
  @override
  String get start => 'Start';
  @override
  String get starting => 'Starting…';
  @override
  String get statusBar => 'Status bar';
  @override
  String get statusCompleted => 'Completed';
  @override
  String get statusFailed => 'Failed';
  @override
  String get statusIdle => 'Idle';
  @override
  String get statusLabel => 'Status';
  @override
  String get statusPending => 'Pending';
  @override
  String get statusRunning => 'Running';
  @override
  String get statusUnknown => 'Unknown status';
  @override
  String get statusWaiting => 'Waiting';
  @override
  String get statusWaitingApproval => 'Waiting for approval';
  @override
  String get stay => 'Stay';
  @override
  String get stepName => 'Step name';
  @override
  String get steps => 'Steps';
  @override
  String get stepsCacheMissing => 'Step info for this workflow was not found (the app may have been restarted) — create a new workflow.';
  @override
  String get stepsRequired => 'Add at least one step before running the workflow.';
  @override
  String get stop => 'Stop';
  @override
  String get submit => 'Submit';
  @override
  String get submitTask => 'Submit task';
  @override
  String get tabSize => 'Tab size';
  @override
  String get tabSizeSubtitle => 'Tab width (spaces)';
  @override
  String get taskAccepted => '✓ Task accepted';
  @override
  String get taskDetail => 'Task details';
  @override
  String get taskErrorMark => '✗ Error';
  @override
  String get taskIdCopied => 'Task ID copied';
  @override
  String get taskIdLabel => 'Task ID';
  @override
  String get taskPriority => 'Priority';
  @override
  String get tasksLoadFailed => 'Could not load tasks';
  @override
  String get tasksTitle => 'Tasks';
  @override
  String get terminalConfirmTitle => 'Confirm command';
  @override
  String get terminalHelpText => 'This is a COMMAND line, not natural language: ls, touch notes.txt.\nFor plain-language instructions use the Agent screen (or Chat → Do it with the agent).\nThere is no shell: &&, ;, | and > are treated as plain arguments.\nRisky commands ask for approval; forbidden ones do not run.\nEvery run is written to the Audit Logs.';
  @override
  String get terminalNoOutput => '(no output — command may have succeeded silently)';
  @override
  String get terminalNotApproved => 'Not run (not approved).';
  @override
  String get terminalShellCloseEntry => 'close shell';
  @override
  String get terminalShellCloseTooltip => 'Close shell';
  @override
  String get terminalShellOpenEntry => 'open shell';
  @override
  String get terminalShellReason => 'Unlike single-line command mode, the shell stays open for the whole session and commands still go through the policy engine. Every run is written to the Audit Logs. Open it?';
  @override
  String get terminalStatusCancelled => 'cancelled';
  @override
  String get terminalStatusDenied => 'denied';
  @override
  String get terminalStatusDone => 'done';
  @override
  String get terminalStatusError => 'error';
  @override
  String get terminalStatusFailed => 'failed';
  @override
  String get terminalStatusRunning => 'running…';
  @override
  String get terminalTitle => 'Terminal';
  @override
  String get test => 'Test';
  @override
  String get theme => 'Theme';
  @override
  String get themeDark => 'Dark';
  @override
  String get themeLight => 'Light';
  @override
  String get themeSubtitle => 'Light, dark, or system';
  @override
  String get themeSystem => 'System';
  @override
  String get toolActivity => 'TOOL ACTIVITY';
  @override
  String get toolCall => 'Tool call';
  @override
  String get toolName => 'Tool name';
  @override
  String get toolNameHint => 'lowercase, digits, _ (max 48)';
  @override
  String get toolRan => 'Tool ran';
  @override
  String get totalNodes => 'Total nodes';
  @override
  String get undoChange => 'Undo';
  @override
  String get undoChangeDone => 'Change undone';
  @override
  String get undoChangeDoneDetail => 'This change was reverted.';
  @override
  String get undoChangeTitle => 'Undo this change?';
  @override
  String get undoOnlyIfUnedited => 'If you edited the file afterward, it will not be reverted.';
  @override
  String get unsavedChangeExists => 'You have unsaved changes';
  @override
  String get unsavedChanges => 'Unsaved changes';
  @override
  String get unstage => 'Unstage';
  @override
  String get updatedLabel => 'Updated';
  @override
  String get verification => 'VERIFICATION';
  @override
  String get verify => 'Verify';
  @override
  String get verifyAnchor => 'Verify anchor';
  @override
  String get viewCleared => 'View cleared';
  @override
  String get viewName => 'View name';
  @override
  String get waitLabel => 'Wait:';
  @override
  String get wasmDeleteModule => 'Delete module';
  @override
  String get wasmEntrypointHint => 'Enter the WASM export name as entrypoint';
  @override
  String get wasmHashCopied => 'Hash copied';
  @override
  String get wasmModulesTitle => 'WASM Modules';
  @override
  String get wasmPickAndUpload => 'Choose a .wasm file and upload';
  @override
  String get wasmPickFile => 'Choose .wasm file';
  @override
  String get wasmRegisterAgentTool => 'Register as agent tool';
  @override
  String get wasmTaskHashFills => 'Hash is filled automatically on the Submit Task screen';
  @override
  String get wasmUsage => 'WASM module usage';
  @override
  String get wordWrap => 'Word wrap';
  @override
  String get workflowBuilderHint => 'Start with "Add step". Steps run in order.\nAdd dependencies for parallel flow.';
  @override
  String get workflowDetail => 'Workflow detail';
  @override
  String get workflowEmpty => 'No workflows yet\nAdd steps and pick dependencies to create one';
  @override
  String get workflowId => 'Workflow ID';
  @override
  String get workflowIdCopied => 'Workflow ID copied';
  @override
  String get workflowManagement => 'Workflow management';
  @override
  String get workflowName => 'Workflow name';
  @override
  String get workflowNameRequired => 'Workflow name cannot be empty.';
  @override
  String get workflowRestarted => 'Workflow restarted';
  @override
  String get workflowStarted => 'Workflow started';
  @override
  String get workflowTitle => 'Workflows';
  @override
  String get you => 'You';
  @override
  String activeModelChangeFailed(String error) => 'Could not change the active model: $error';
  @override
  String agentIdsCopied(int count) => '$count agent ID(s) copied';
  @override
  String aiProvidersLoadFailed(int count) => '$count AI provider(s) could not be loaded.';
  @override
  String aiProvidersPartialLoadFailed(String errors) => 'Some AI providers could not be loaded:\n$errors';
  @override
  String ambiguity(String question) => 'Ambiguity: $question';
  @override
  String anchorBrokenDetail(int pos) => 'The hash sits at record #$pos, but the chain has an inconsistency (see the banner above).';
  @override
  String anchorMissingDetail(int window, String oldest) => 'There are two possible causes and they cannot be told apart: the anchor is old enough to fall outside the $window-record window in this view$oldest, or records may have been deleted or modified.';
  @override
  String anchorOldestRecord(String date) => ' (oldest record: $date)';
  @override
  String anchorVerifiedDetail(int pos, int after) => 'This hash is record #$pos in the chain; $after events were added after it. History up to the anchor moment is intact.';
  @override
  String approveRoutine(int count) => 'Approve routine ones ($count)';
  @override
  String attemptAgo(int attempts, String ago) => 'Attempt $attempts · $ago';
  @override
  String awaitingApprovalTool(String tool) => 'Awaiting approval: $tool';
  @override
  String backupInfo(String note) => 'An MekanZeka v2 backup bundles the real WASM binary files into a ZIP. $note';
  @override
  String builtinCommandsList(String commands) => 'Built-in mode: only these commands are available on this device:\n$commands';
  @override
  String cancelCount(int count) => 'Cancel ($count)';
  @override
  String cancelFailed(String error) => 'Cancel failed: $error';
  @override
  String cancelTaskBody(String id) => 'Task $id will be stopped. This cannot be undone.';
  @override
  String cancelTasksTitle(int count) => 'Cancel $count task(s)?';
  @override
  String capabilityNeededBody(String names) => 'This request seems to need the "$names" permission. While it is off, the agent cannot see the related tool; tasks such as deleting/moving files may be left undone.\n\nIf you turn it on, every delete/move still goes to Pending Approvals.';
  @override
  String chainHead(String head) => 'Chain head: $head…';
  @override
  String commandFailed(String id, String error) => 'Command failed: $id — $error';
  @override
  String compiledLoaded(String hash, int size) => '✓ Compiled & uploaded\nHash: $hash…\nSize: $size bytes';
  @override
  String connectionError(String error) => '⚠️ Connection error: $error';
  @override
  String cursorsCount(int count) => '$count cursors · Esc to clear';
  @override
  String customizedCommandSubtitle(String category) => '$category · customized';
  @override
  String deleteModuleConfirm(String name) => 'Delete $name? This cannot be undone.';
  @override
  String diffFailed(String error) => 'Could not load diff: $error';
  @override
  String eventsReadFailed(String error) => 'Could not read events: $error';
  @override
  String executionShort(String id) => 'execution $id';
  @override
  String fileExceedsLimit(String name) => '$name exceeds the 8 MB limit; skipped.';
  @override
  String fontSizeThemeDefault(String size) => 'Theme default ($size)';
  @override
  String githubConnectionOk(String summary) => 'Connection OK: $summary';
  @override
  String goalCount(int n) => '$n goals';
  @override
  String highRiskExcluded(int count) => '$count high-risk request(s) are not included in bulk approve; review them one by one.';
  @override
  String intentRiskSummary(String risk) => 'risk $risk';
  @override
  String kindValue(String kind) => 'Type: $kind';
  @override
  String listRefreshFailed(String error) => 'Could not refresh the list: $error';
  @override
  String modelsFetchFailed(String error) => 'Could not list models: $error';
  @override
  String moduleUploaded(String name, String size) => '✅ $name uploaded ($size)';
  @override
  String moreLinesScm(int n) => '… $n more lines (full content in Source Control)';
  @override
  String noViewForActivity(String id) => 'No view registered for activity "$id".';
  @override
  String permissionsSummary(String summary) => 'Permissions: $summary';
  @override
  String providerSaved(String name) => '$name saved';
  @override
  String recentCommandSubtitle(String category) => '$category · recently used';
  @override
  String registerFailed(String error) => 'Registration failed: $error';
  @override
  String registeredAsAgentTool(String name) => '"$name" registered as an agent tool';
  @override
  String rejectApprovalsTitle(int count) => 'Reject $count pending approval(s)?';
  @override
  String rejectCount(int count) => 'Reject ($count)';
  @override
  String renamedTo(String fromPath, String toPath) => 'Renamed: $fromPath → $toPath';
  @override
  String restartCount(int count) => 'Restart ($count)';
  @override
  String restartFailed(String error) => 'Could not restart: $error';
  @override
  String restartWorkflowsTitle(int count) => 'Restart $count workflow(s)?';
  @override
  String restoreConfirmBody(int count) => '$count WASM records and editor data will overwrite existing data. Continue?';
  @override
  String retryCount(int count) => 'Retry ($count)';
  @override
  String retryFailed(String error) => 'Retry failed: $error';
  @override
  String saveFailed(String error) => 'Could not save: $error';
  @override
  String selectedCount(int count) => '$count selected';
  @override
  String shortcutTakenBy(String command) => 'This shortcut is currently assigned to "$command". Saving will take it from there.';
  @override
  String showDiffStats(int added, int removed) => 'Show diff (+$added −$removed)';
  @override
  String sortBy(String sort) => 'Sort: $sort';
  @override
  String stepAwaitingApproval(String step) => '$step — awaiting approval';
  @override
  String stepLabel(int n) => 'Step $n';
  @override
  String taskIdsCopied(int count) => '$count task ID(s) copied';
  @override
  String taskRequeued(String id) => 'Task re-queued: $id…';
  @override
  String templateTitle(String name) => '$name template';
  @override
  String undoChangeBody(String path) => '$path will return to the state BEFORE the agent\'s change.';
  @override
  String unknownCommand(String id) => 'Unknown command: $id';
  @override
  String unsavedChangesBody(String fileName) => 'There are unsaved changes in “$fileName”. Close without saving?';
  @override
  String workflowIdsCopied(int count) => '$count workflow ID(s) copied';
}
