import React, {useCallback, useEffect, useState} from 'react';
import {
  ActivityIndicator,
  Image,
  Linking,
  Modal,
  Pressable,
  RefreshControl,
  ScrollView,
  StyleSheet,
  Text,
  TextInput,
  View,
} from 'react-native';
import SchoolsLogo from '../../assets/building-icon.svg';
import MaxCodeLogo from '../../assets/max-code-icon.svg';
import FreePlanLogo from '../../assets/max-plan-free.svg';
import StudentPlanLogo from '../../assets/max-plan-student.svg';
import PlusPlanLogo from '../../assets/max-plan-plus.svg';
import ProPlanLogo from '../../assets/max-plan-pro.svg';
import UltraPlanLogo from '../../assets/max-plan-ultra.svg';
import OnePlanLogo from '../../assets/max-plan-one.svg';
import {maxApi, MaxApiError} from '../services/maxApi';

type JsonMap = Record<string, unknown>;
type PlanTier = 'FREE' | 'STUDENT' | 'PLUS' | 'PRO' | 'ULTRA' | 'ONE';
const PLAN_IDENTITIES: Record<PlanTier, {label: string; Icon: React.ComponentType<{width?: number; height?: number}>}> = {
  FREE: {label: 'Free', Icon: FreePlanLogo},
  STUDENT: {label: 'Student', Icon: StudentPlanLogo},
  PLUS: {label: 'Plus', Icon: PlusPlanLogo},
  PRO: {label: 'Pro', Icon: ProPlanLogo},
  ULTRA: {label: 'Ultra', Icon: UltraPlanLogo},
  ONE: {label: 'One', Icon: OnePlanLogo},
};
function planIdentity(tier: unknown) {
  const key = textValue(tier, 'FREE').toUpperCase() as PlanTier;
  return PLAN_IDENTITIES[key] ?? PLAN_IDENTITIES.FREE;
}
function formatDate(value: unknown): string {
  if (typeof value !== 'string' || !value) return '';
  const date = new Date(value);
  return Number.isNaN(date.getTime()) ? '' : date.toLocaleDateString(undefined, {year: 'numeric', month: 'short', day: 'numeric'});
}

const palette = {
  background: '#090A0C',
  surface: '#14171D',
  raised: '#1B2028',
  border: '#2A303A',
  text: '#F4F6F8',
  muted: '#929AA5',
  accent: '#83B6FF',
  danger: '#FF8585',
};

function mapValue(value: unknown): JsonMap {
  return value && typeof value === 'object' && !Array.isArray(value)
    ? value as JsonMap
    : {};
}

function textValue(value: unknown, fallback = ''): string {
  return typeof value === 'string' || typeof value === 'number'
    ? String(value)
    : fallback;
}

function SectionHeading({title, count}: {title: string; count?: number}): React.JSX.Element {
  return (
    <View style={styles.sectionHeading}>
      <Text style={styles.sectionTitle}>{title}</Text>
      {typeof count === 'number' ? <Text style={styles.count}>{count}</Text> : null}
    </View>
  );
}

function EmptyLine({children}: {children: string}): React.JSX.Element {
  return <Text style={styles.emptyLine}>{children}</Text>;
}

function FeedCard({title, detail, meta}: {title: string; detail?: string; meta?: string}): React.JSX.Element {
  return (
    <View style={styles.feedCard}>
      <Text style={styles.feedTitle}>{title}</Text>
      {detail ? <Text style={styles.feedDetail}>{detail}</Text> : null}
      {meta ? <Text style={styles.feedMeta}>{meta}</Text> : null}
    </View>
  );
}

type SchoolFeed = {
  announcements: JsonMap[];
  assignments: JsonMap[];
  timetable: JsonMap[];
};

export function SchoolsScreen(): React.JSX.Element {
  const [memberships, setMemberships] = useState<JsonMap[]>([]);
  const [feeds, setFeeds] = useState<Record<string, SchoolFeed>>({});
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');

  const load = useCallback(async () => {
    setLoading(true);
    setError('');
    try {
      const nextMemberships = await maxApi.schoolMemberships();
      const nextFeeds: Record<string, SchoolFeed> = {};
      await Promise.all(nextMemberships.map(async membership => {
        const school = mapValue(membership.school);
        const schoolId = textValue(school.id);
        if (!schoolId) return;
        const role = textValue(membership.role).toUpperCase();
        const canSeeClassData = ['OWNER', 'ADMIN', 'TEACHER', 'STUDENT'].includes(role);
        const safe = async (request: Promise<JsonMap[]>): Promise<JsonMap[]> => {
          try {
            return await request;
          } catch {
            return [];
          }
        };
        const [announcements, assignments, timetable] = await Promise.all([
          safe(maxApi.schoolAnnouncements(schoolId)),
          canSeeClassData ? safe(maxApi.schoolAssignments(schoolId)) : Promise.resolve([]),
          canSeeClassData ? safe(maxApi.schoolTimetable(schoolId)) : Promise.resolve([]),
        ]);
        nextFeeds[schoolId] = {announcements, assignments, timetable};
      }));
      setMemberships(nextMemberships);
      setFeeds(nextFeeds);
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : 'Could not load school information.');
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => { void load(); }, [load]);

  const dayName = (value: unknown) => {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const day = Number(value);
    return Number.isInteger(day) && day >= 1 && day <= 7 ? days[day - 1] : '';
  };

  return (
    <ScrollView
      style={styles.screen}
      contentContainerStyle={styles.screenContent}
      refreshControl={<RefreshControl refreshing={loading} onRefresh={load} tintColor={palette.accent} />}>
      <View style={styles.pageHeading}>
        <SchoolsLogo width={34} height={34} />
        <View style={styles.pageHeadingCopy}>
          <Text style={styles.pageTitle}>MAX AI for Schools</Text>
          <Text style={styles.pageSubtitle}>Your school updates and learning activity</Text>
        </View>
      </View>

      {error ? <Text style={styles.errorText}>{error}</Text> : null}
      {!loading && memberships.length === 0 ? (
        <View style={styles.emptyPanel}>
          <SchoolsLogo width={62} height={62} />
          <Text style={styles.emptyTitle}>No school connected yet</Text>
          <Text style={styles.emptyDescription}>
            Your account has Schools access, but it is not currently an active member of a school. Join a school or accept an invitation to see its updates here.
          </Text>
          <Pressable style={styles.primaryAction}
            onPress={() => { void Linking.openURL('https://schools.max-ai.name.ng').catch(() => setError('Could not open MAX AI for Schools.')); }}>
            <Text style={styles.primaryActionText}>Open MAX AI for Schools</Text>
          </Pressable>
        </View>
      ) : null}

      {memberships.map((membership, index) => {
        const school = mapValue(membership.school);
        const id = textValue(school.id);
        const feed = feeds[id] ?? {announcements: [], assignments: [], timetable: []};
        const logoUrl = textValue(school.logoUrl);
        return (
          <View key={id || String(index)} style={styles.schoolPanel}>
            <View style={styles.schoolHeading}>
              {logoUrl ? (
                <Image source={{uri: logoUrl}} style={styles.schoolLogo} />
              ) : (
                <View style={styles.schoolLogoFallback}><SchoolsLogo width={34} height={34} /></View>
              )}
              <View style={styles.schoolHeadingCopy}>
                <Text style={styles.schoolName}>{textValue(school.name, 'Your school')}</Text>
                <Text style={styles.schoolRole}>{textValue(membership.role, 'MEMBER').replace(/_/g, ' ')}</Text>
              </View>
              <Text style={styles.verifiedMark}>✓</Text>
            </View>

            <SectionHeading title="Announcements" count={feed.announcements.length} />
            {feed.announcements.length === 0 ? <EmptyLine>No new announcements.</EmptyLine> :
              feed.announcements.slice(0, 5).map((item, itemIndex) => (
                <FeedCard key={textValue(item.id, String(itemIndex))}
                  title={textValue(item.title, 'Announcement')}
                  detail={textValue(item.content)}
                  meta={textValue(item.publishedAt)} />
              ))}

            <SectionHeading title="Assignments" count={feed.assignments.length} />
            {feed.assignments.length === 0 ? <EmptyLine>No assignments available.</EmptyLine> :
              feed.assignments.slice(0, 5).map((item, itemIndex) => {
                const subject = mapValue(item.subject);
                const classroom = mapValue(item.classroom);
                const detail = [
                  textValue(subject.name),
                  textValue(classroom.name),
                  item.dueAt ? 'Due ' + textValue(item.dueAt) : '',
                ].filter(Boolean).join(' · ');
                return <FeedCard key={textValue(item.id, String(itemIndex))}
                  title={textValue(item.title, 'Assignment')}
                  detail={detail}
                  meta={textValue(item.status)} />;
              })}

            <SectionHeading title="Timetable" count={feed.timetable.length} />
            {feed.timetable.length === 0 ? <EmptyLine>No timetable entries available.</EmptyLine> :
              feed.timetable.slice(0, 7).map((item, itemIndex) => {
                const subject = mapValue(item.subject);
                const detail = [
                  dayName(item.dayOfWeek),
                  [textValue(item.startTime), textValue(item.endTime)].filter(Boolean).join('–'),
                  textValue(item.venue),
                ].filter(Boolean).join(' · ');
                return <FeedCard key={textValue(item.id, String(itemIndex))}
                  title={textValue(subject.name, 'Class')}
                  detail={detail}
                  meta={textValue(mapValue(item.classroom).name)} />;
              })}
          </View>
        );
      })}
    </ScrollView>
  );
}

export function MaxCodeScreen(): React.JSX.Element {
  const [projects, setProjects] = useState<JsonMap[]>([]);
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState('');
  const [createOpen, setCreateOpen] = useState(false);
  const [projectName, setProjectName] = useState('');
  const [selectedProject, setSelectedProject] = useState<JsonMap | null>(null);
  const [projectFiles, setProjectFiles] = useState<JsonMap[]>([]);
  const [detailLoading, setDetailLoading] = useState(false);
  const [catalog, setCatalog] = useState<JsonMap | null>(null);
  const [subscription, setSubscription] = useState<JsonMap | null>(null);
  const [planOpen, setPlanOpen] = useState(false);
  const [checkoutBusy, setCheckoutBusy] = useState('');
  const [fileEditorOpen, setFileEditorOpen] = useState(false);
  const [fileLoading, setFileLoading] = useState(false);
  const [fileSaving, setFileSaving] = useState(false);
  const [editingFile, setEditingFile] = useState<JsonMap | null>(null);
  const [editingPath, setEditingPath] = useState('');
  const [editingContent, setEditingContent] = useState('');
  const [generationPrompt, setGenerationPrompt] = useState('');
  const [generationBusy, setGenerationBusy] = useState(false);
  const [generationJobs, setGenerationJobs] = useState<JsonMap[]>([]);
  const [buildJobs, setBuildJobs] = useState<JsonMap[]>([]);
  const [buildBusy, setBuildBusy] = useState(false);

  const load = useCallback(async () => {
    setLoading(true);
    setError('');
    const [projectResult, catalogResult, subscriptionResult] = await Promise.allSettled([
      maxApi.maxCodeProjects(),
      maxApi.maxCodeCatalog(),
      maxApi.subscriptionMe(),
    ]);
    if (projectResult.status === 'fulfilled') setProjects(projectResult.value);
    else setError(projectResult.reason instanceof Error ? projectResult.reason.message : 'Could not load MAX Code projects.');
    if (catalogResult.status === 'fulfilled') setCatalog(catalogResult.value);
    else if (projectResult.status === 'fulfilled') setError(catalogResult.reason instanceof Error ? catalogResult.reason.message : 'Could not load MAX Code plan information.');
    if (subscriptionResult.status === 'fulfilled') setSubscription(subscriptionResult.value);
    setLoading(false);
  }, []);

  const startCheckout = useCallback(async (product: 'STANDALONE' | 'ADDON') => {
    if (checkoutBusy) return;
    setCheckoutBusy(product);
    setError('');
    try {
      const checkout = await maxApi.maxCodeCheckout(product);
      const url = textValue(checkout.authorizationUrl);
      if (!url) throw new Error('MAX Auth did not return a checkout link. Please try again later.');
      await Linking.openURL(url);
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : 'Could not start MAX Code checkout.');
    } finally {
      setCheckoutBusy('');
    }
  }, [checkoutBusy]);

  const accountCountry = textValue(catalog?.country).toUpperCase();
  const currency = textValue(catalog?.currency, accountCountry === 'NG' ? 'NGN' : 'USD').toUpperCase();
  const products = Array.isArray(catalog?.products) ? catalog.products.map(mapValue) : [];
  const usage = mapValue(catalog?.usage);
  const activeSubscription = mapValue(catalog?.activeSubscription);
  const usageSource = textValue(usage.source || catalog?.source).toUpperCase();
  const baseSubscription = mapValue(subscription?.subscription);
  const activeTier = textValue(subscription?.tier, 'FREE').toUpperCase();
  const basePlan = planIdentity(activeTier);
  const BasePlanIcon = basePlan.Icon;
  const isMaxOneIncluded = catalog?.maxOneIncluded === true || usageSource === 'MAX_ONE_INCLUDED';
  const purchaseSource = textValue(activeSubscription.purchaseSource).toUpperCase();
  const codeExpiry = isMaxOneIncluded
    ? formatDate(baseSubscription.currentPeriodEnd)
    : formatDate(activeSubscription.currentPeriodEnd || usage.periodEnd);
  const usageLimit = Number(usage.limit ?? usage.allowance ?? 0);
  const usageUsed = Number(usage.used ?? usage.consumed ?? 0);
  const usagePercent = usageLimit > 0 ? Math.max(0, Math.min(100, usageUsed / usageLimit * 100)) : 0;
  const formatPrice = (value: unknown) => {
    const amount = Number(value);
    if (!Number.isFinite(amount)) return 'Price unavailable';
    return currency === 'NGN'
      ? '₦' + amount.toLocaleString('en-NG', {maximumFractionDigits: 0})
      : '

  useEffect(() => { void load(); }, [load]);

  const createProject = useCallback(async () => {
    const name = projectName.trim();
    if (!name || saving) return;
    setSaving(true);
    setError('');
    try {
      await maxApi.createMaxCodeProject(name);
      setProjectName('');
      setCreateOpen(false);
      await load();
    } catch (cause) {
      setError(cause instanceof MaxApiError ? cause.message : cause instanceof Error ? cause.message : 'Could not create this project.');
    } finally {
      setSaving(false);
    }
  }, [load, projectName, saving]);

  const openProject = useCallback(async (project: JsonMap) => {
    const id = textValue(project.id);
    if (!id) return;
    setDetailLoading(true);
    try {
      const [detail, nextGenerationJobs, nextBuildJobs] = await Promise.all([
        maxApi.maxCodeProject(id),
        maxApi.maxCodeGenerationJobs(id).catch(() => []),
        maxApi.maxCodeBuildHistory(id).catch(() => []),
      ]);
      const files = Array.isArray(detail.files) ? detail.files.map(mapValue) : [];
      setProjectFiles(files);
      setGenerationJobs(nextGenerationJobs);
      setBuildJobs(nextBuildJobs);
      setSelectedProject({...project, ...detail});
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : 'Could not open this project.');
    } finally {
      setDetailLoading(false);
    }
  }, []);

  const openProjectFile = useCallback(async (file: JsonMap) => {
    const projectId = textValue(selectedProject?.id);
    const fileId = textValue(file.id);
    if (!projectId || !fileId) return;
    setFileLoading(true);
    try {
      const fullFile = await maxApi.maxCodeProjectFile(projectId, fileId);
      setEditingFile(fullFile);
      setEditingPath(textValue(fullFile.path));
      setEditingContent(textValue(fullFile.content));
      setFileEditorOpen(true);
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : 'Could not open this source file.');
    } finally {
      setFileLoading(false);
    }
  }, [selectedProject]);

  const saveProjectFile = useCallback(async () => {
    const projectId = textValue(selectedProject?.id);
    if (!projectId || !editingPath.trim() || fileSaving) return;
    setFileSaving(true);
    try {
      await maxApi.saveMaxCodeProjectFile(projectId, {
        path: editingPath.trim(),
        content: editingContent,
        mimeType: textValue(editingFile?.mimeType) || undefined,
      });
      const detail = await maxApi.maxCodeProject(projectId);
      setProjectFiles(Array.isArray(detail.files) ? detail.files.map(mapValue) : []);
      setFileEditorOpen(false);
      setEditingFile(null);
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : 'Could not save this source file.');
    } finally {
      setFileSaving(false);
    }
  }, [editingContent, editingFile, editingPath, fileSaving, selectedProject]);

  const runProjectGeneration = useCallback(async () => {
    const projectId = textValue(selectedProject?.id);
    const prompt = generationPrompt.trim();
    if (!projectId || !prompt || generationBusy) return;
    setGenerationBusy(true);
    setError('');
    try {
      await maxApi.generateMaxCodeProjectTask(projectId, prompt, true);
      setGenerationPrompt('');
      setGenerationJobs(await maxApi.maxCodeGenerationJobs(projectId));
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : 'Could not start the MAX Code task.');
    } finally {
      setGenerationBusy(false);
    }
  }, [generationBusy, generationPrompt, selectedProject]);

  const startAndroidBuild = useCallback(async (format: 'APK' | 'AAB') => {
    const projectId = textValue(selectedProject?.id);
    if (!projectId || buildBusy) return;
    setBuildBusy(true);
    setError('');
    try {
      await maxApi.startMaxCodeAndroidBuild(projectId, format);
      setBuildJobs(await maxApi.maxCodeBuildHistory(projectId));
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : 'Could not queue the Android build.');
    } finally {
      setBuildBusy(false);
    }
  }, [buildBusy, selectedProject]);

  return (
    <View style={styles.screen}>
      <ScrollView
        contentContainerStyle={styles.screenContent}
        refreshControl={<RefreshControl refreshing={loading} onRefresh={load} tintColor={palette.accent} />}>
        <View style={styles.pageHeading}>
          <View style={styles.codeMark}><Text style={styles.codeMarkText}>{'</>'}</Text></View>
          <View style={styles.pageHeadingCopy}>
            <Text style={styles.pageTitle}>MAX Code</Text>
            <Text style={styles.pageSubtitle}>Your development projects</Text>
          </View>
          <Pressable accessibilityRole="button" accessibilityLabel="Create project"
            style={styles.addButton} onPress={() => setCreateOpen(true)}>
            <Text style={styles.addButtonText}>＋</Text>
          </Pressable>
        </View>

        <View style={styles.planSummaryCard}>
          <View style={styles.planSummaryTop}>
            <View style={styles.projectCopy}>
              <View style={styles.planIdentityRow}>
                {isMaxOneIncluded ? <OnePlanLogo width={28} height={28} /> : <MaxCodeLogo width={28} height={28} />}
                <View style={styles.projectCopy}>
                  <Text style={styles.planEyebrow}>YOUR MAX CODE PLAN</Text>
                  <Text style={styles.planSummaryTitle}>
                    {isMaxOneIncluded ? 'Included with MAX One' : activeSubscription.status ? (purchaseSource === 'ADDON' ? 'MAX Code add-on' : 'Standalone MAX Code') + ' · ' + textValue(activeSubscription.status).replace(/_/g, ' ').toLowerCase() : 'MAX Code access'}
                  </Text>
                </View>
              </View>
              <Text style={styles.planSummaryMeta}>
                {usageLimit > 0 ? usageUsed.toLocaleString() + ' of ' + usageLimit.toLocaleString() + ' monthly requests used' : 'Your coding usage and subscription are managed by MAX Auth.'}
              </Text>
              {codeExpiry ? <Text style={styles.planExpiry}>{isMaxOneIncluded ? 'MAX One plan period ends ' : activeSubscription.cancelAtPeriodEnd === true ? 'MAX Code access ends ' : 'MAX Code renews '}{codeExpiry}</Text> : null}
            </View>
            <Pressable accessibilityRole="button" onPress={() => setPlanOpen(true)} style={styles.planViewButton}>
              <Text style={styles.planViewButtonText}>Plans</Text>
            </Pressable>
          </View>
          {usageLimit > 0 ? (
            <View style={styles.usageTrack}><View style={[styles.usageFill, {width: usagePercent + '%'}]} /></View>
          ) : null}
          <Text style={styles.planFootnote}>
            {isMaxOneIncluded ? 'MAX Code is a benefit of your MAX One plan, not a separate add-on.' : activeSubscription.status ? 'Billing and cancellation are controlled securely by MAX Auth.' : 'Choose a plan to activate your MAX Code allowance.'}
          </Text>
        </View>

        {error ? <Text style={styles.errorText}>{error}</Text> : null}
        {loading ? <ActivityIndicator color={palette.accent} style={styles.loader} /> : null}
        {!loading && projects.length === 0 ? (
          <View style={styles.emptyPanel}>
            <Text style={styles.codeEmptyGlyph}>{'</>'}</Text>
            <Text style={styles.emptyTitle}>No projects yet</Text>
            <Text style={styles.emptyDescription}>Create a project to start building with MAX Code.</Text>
            <Pressable style={styles.primaryAction} onPress={() => setCreateOpen(true)}>
              <Text style={styles.primaryActionText}>Create project</Text>
            </Pressable>
          </View>
        ) : null}

        {projects.map((project, index) => (
          <Pressable key={textValue(project.id, String(index))} onPress={() => void openProject(project)}
            style={styles.projectCard}>
            <View style={styles.projectIcon}><Text style={styles.projectIconText}>{'</>'}</Text></View>
            <View style={styles.projectCopy}>
              <Text style={styles.projectName}>{textValue(project.name, 'Untitled project')}</Text>
              <Text style={styles.projectMeta}>
                {textValue(project.fileCount, '0')} files · Updated {textValue(project.lastActivityAt ?? project.updatedAt, 'recently')}
              </Text>
            </View>
            <Text style={styles.chevron}>›</Text>
          </Pressable>
        ))}
      </ScrollView>

      <Modal visible={createOpen} transparent animationType="fade" onRequestClose={() => setCreateOpen(false)}>
        <View style={styles.modalBackdrop}>
          <View style={styles.dialog}>
            <Text style={styles.dialogTitle}>New MAX Code project</Text>
            <TextInput value={projectName} onChangeText={setProjectName}
              placeholder="Project name" placeholderTextColor={palette.muted}
              maxLength={100} autoFocus style={styles.projectInput} />
            <View style={styles.dialogActions}>
              <Pressable onPress={() => setCreateOpen(false)} style={styles.secondaryAction}>
                <Text style={styles.secondaryActionText}>Cancel</Text>
              </Pressable>
              <Pressable disabled={!projectName.trim() || saving} onPress={() => void createProject()}
                style={[styles.primaryAction, (!projectName.trim() || saving) && styles.disabledAction]}>
                {saving ? <ActivityIndicator color="#08111D" /> : <Text style={styles.primaryActionText}>Create</Text>}
              </Pressable>
            </View>
          </View>
        </View>
      </Modal>

      <Modal visible={planOpen} transparent animationType="slide" onRequestClose={() => setPlanOpen(false)}>
        <View style={styles.modalBackdrop}>
          <View style={styles.planSheet}>
            <View style={styles.sheetHeading}>
              <View style={styles.projectCopy}>
                <Text style={styles.dialogTitle}>MAX Code plans</Text>
                <Text style={styles.pageSubtitle}>Secure subscriptions powered by MAX Auth</Text>
              </View>
              <Pressable accessibilityRole="button" accessibilityLabel="Close plans" onPress={() => setPlanOpen(false)}>
                <Text style={styles.closeButton}>×</Text>
              </Pressable>
            </View>
            {isMaxOneIncluded ? (
              <View style={styles.planOption}>
                <View style={styles.planOptionHeader}>
                  <OnePlanLogo width={34} height={34} />
                  <View style={styles.projectCopy}>
                    <Text style={styles.planOptionTitle}>MAX One</Text>
                    <Text style={styles.planOptionPrice}>Included</Text>
                  </View>
                  <Text style={styles.planAllowance}>PLAN BENEFIT</Text>
                </View>
                <Text style={styles.planOptionDescription}>MAX Code comes with MAX One. No MAX Code add-on or separate checkout is needed.</Text>
                {codeExpiry ? <Text style={styles.planExpiry}>Your MAX One subscription period ends {codeExpiry}.</Text> : null}
              </View>
            ) : (
              products.map((product, index) => {
                const code = textValue(product.code);
                const available = product.available === true;
                return (
                  <View key={code || String(index)} style={styles.planOption}>
                    <View style={styles.planOptionHeader}>
                      <View style={styles.projectCopy}>
                        <Text style={styles.planOptionTitle}>{textValue(product.name, code === 'ADDON' ? 'MAX Code add-on' : 'MAX Code')}</Text>
                        <Text style={styles.planOptionPrice}>{formatPrice(product.price)}<Text style={styles.planOptionPeriod}> / month</Text></Text>
                      </View>
                      <Text style={styles.planAllowance}>{Number(product.allowance || 0).toLocaleString()} requests</Text>
                    </View>
                    <Text style={styles.planOptionDescription}>
                      {code === 'ADDON' ? 'Add MAX Code to an eligible paid Student, Plus, Pro or Ultra subscription.' : 'Standalone MAX Code access, independent of your main MAX plan.'}
                    </Text>
                    {available ? (
                      <Pressable disabled={Boolean(checkoutBusy)} onPress={() => void startCheckout(code === 'ADDON' ? 'ADDON' : 'STANDALONE')}
                        style={[styles.primaryAction, checkoutBusy && styles.disabledAction]}>
                        {checkoutBusy === code ? <ActivityIndicator color="#08111D" /> : <Text style={styles.primaryActionText}>Continue to secure checkout</Text>}
                      </Pressable>
                    ) : (
                      <Text style={styles.planUnavailable}>{activeSubscription.status ? 'An active or pending MAX Code subscription already exists.' : 'This option is not available for your current MAX plan.'}</Text>
                    )}
                  </View>
                );
              })
            )}
            <Text style={styles.planLegal}>Prices and eligibility are supplied by MAX Auth for your account region. Payments are verified by the billing provider; access is not granted by the app itself.</Text>
          </View>
        </View>
      </Modal>

      <Modal visible={selectedProject !== null} transparent animationType="slide"
        onRequestClose={() => setSelectedProject(null)}>
        <View style={styles.modalBackdrop}>
          <View style={styles.projectSheet}>
            <View style={styles.sheetHeading}>
              <View style={styles.projectCopy}>
                <Text style={styles.dialogTitle}>{textValue(selectedProject?.name, 'Project')}</Text>
                <Text style={styles.pageSubtitle}>{projectFiles.length} project files</Text>
              </View>
              <Pressable onPress={() => setSelectedProject(null)}><Text style={styles.closeButton}>×</Text></Pressable>
            </View>
            {detailLoading || fileLoading ? <ActivityIndicator color={palette.accent} /> : null}
            {projectFiles.length === 0 ? <EmptyLine>No source files have been added yet. Ask MAX to create files or add a source file from the editor.</EmptyLine> :
              <ScrollView style={styles.fileList}>
                {projectFiles.slice(0, 50).map((file, index) => (
                  <Pressable key={textValue(file.id, String(index))} style={styles.fileRow} onPress={() => void openProjectFile(file)}>
                    <Text style={styles.fileGlyph}>▤</Text>
                    <View style={styles.projectCopy}>
                      <Text style={styles.fileName}>{textValue(file.path, 'Project file')}</Text>
                      <Text style={styles.feedMeta}>{textValue(file.mimeType)}</Text>
                    </View>
                    <Text style={styles.chevron}>›</Text>
                  </Pressable>
                ))}
              </ScrollView>}
            <View style={styles.workspaceActions}>
              <Text style={styles.sectionTitle}>Ask MAX to work on this project</Text>
              <TextInput value={generationPrompt} onChangeText={setGenerationPrompt}
                placeholder="Describe the feature, fix or change you want…"
                placeholderTextColor={palette.muted} multiline style={styles.generationInput} />
              <Pressable disabled={!generationPrompt.trim() || generationBusy}
                onPress={() => void runProjectGeneration()}
                style={[styles.primaryAction, (!generationPrompt.trim() || generationBusy) && styles.disabledAction]}>
                {generationBusy ? <ActivityIndicator color="#08111D" /> : <Text style={styles.primaryActionText}>Start MAX Code task</Text>}
              </Pressable>
            </View>
            {generationJobs.length ? (
              <View style={styles.workspaceActions}>
                <Text style={styles.sectionTitle}>Recent coding tasks</Text>
                {generationJobs.slice(0, 3).map((job, index) => (
                  <FeedCard key={textValue(job.id, String(index))}
                    title={textValue(job.stage, textValue(job.status, 'MAX Code task'))}
                    detail={textValue(job.summary, textValue(job.errorMessage))}
                    meta={textValue(job.status) + (typeof job.progress === 'number' ? ' · ' + job.progress + '%' : '')} />
                ))}
              </View>
            ) : null}
            <View style={styles.workspaceActions}>
              <Text style={styles.sectionTitle}>Android builds</Text>
              <Text style={styles.feedMeta}>Builds are queued on MAX's isolated build workers. A compatible Android or Flutter project is required.</Text>
              <View style={styles.buildButtons}>
                <Pressable disabled={buildBusy} style={[styles.secondaryAction, buildBusy && styles.disabledAction]} onPress={() => void startAndroidBuild('APK')}>
                  <Text style={styles.secondaryActionText}>Build APK</Text>
                </Pressable>
                <Pressable disabled={buildBusy} style={[styles.secondaryAction, buildBusy && styles.disabledAction]} onPress={() => void startAndroidBuild('AAB')}>
                  <Text style={styles.secondaryActionText}>Build AAB</Text>
                </Pressable>
              </View>
              {buildJobs.slice(0, 3).map((job, index) => (
                <FeedCard key={textValue(job.id, String(index))}
                  title={textValue(job.format, 'Android build') + ' · ' + textValue(job.status)}
                  detail={textValue(job.stage, textValue(job.errorMessage))}
                  meta={typeof job.progress === 'number' ? job.progress + '%' : textValue(job.createdAt)} />
              ))}
            </View>
          </View>
        </View>
      </Modal>

      <Modal visible={fileEditorOpen} transparent animationType="slide" onRequestClose={() => setFileEditorOpen(false)}>
        <View style={styles.modalBackdrop}>
          <View style={styles.editorSheet}>
            <View style={styles.sheetHeading}>
              <Text style={styles.dialogTitle}>Project file</Text>
              <Pressable onPress={() => setFileEditorOpen(false)}><Text style={styles.closeButton}>×</Text></Pressable>
            </View>
            <TextInput value={editingPath} onChangeText={setEditingPath}
              placeholder="src/index.ts" placeholderTextColor={palette.muted} style={styles.projectInput} />
            <TextInput value={editingContent} onChangeText={setEditingContent}
              multiline textAlignVertical="top" autoCapitalize="none" autoCorrect={false}
              style={styles.codeEditor} placeholder="Write your source code…" placeholderTextColor={palette.muted} />
            <Pressable disabled={fileSaving || !editingPath.trim()} onPress={() => void saveProjectFile()}
              style={[styles.primaryAction, (fileSaving || !editingPath.trim()) && styles.disabledAction]}>
              {fileSaving ? <ActivityIndicator color="#08111D" /> : <Text style={styles.primaryActionText}>Save file</Text>}
            </Pressable>
          </View>
        </View>
      </Modal>
    </View>
  );
}

const styles = StyleSheet.create({
  screen: {flex: 1, backgroundColor: palette.background},
  screenContent: {paddingHorizontal: 16, paddingTop: 18, paddingBottom: 30, flexGrow: 1},
  pageHeading: {flexDirection: 'row', alignItems: 'center', gap: 12, marginBottom: 18},
  pageHeadingCopy: {flex: 1},
  pageTitle: {color: palette.text, fontSize: 21, fontWeight: '800'},
  pageSubtitle: {color: palette.muted, fontSize: 12, marginTop: 4},
  schoolPanel: {backgroundColor: palette.surface, borderWidth: 1, borderColor: palette.border, borderRadius: 17, padding: 14, marginBottom: 15},
  schoolHeading: {flexDirection: 'row', alignItems: 'center', marginBottom: 18, gap: 11},
  schoolLogo: {width: 42, height: 42, borderRadius: 10},
  schoolLogoFallback: {width: 42, height: 42, alignItems: 'center', justifyContent: 'center'},
  schoolHeadingCopy: {flex: 1},
  schoolName: {color: palette.text, fontSize: 15, fontWeight: '700'},
  schoolRole: {color: palette.muted, fontSize: 10, marginTop: 3},
  verifiedMark: {color: palette.accent, fontSize: 19, fontWeight: '800'},
  sectionHeading: {flexDirection: 'row', alignItems: 'center', gap: 8, marginTop: 12, marginBottom: 8},
  sectionTitle: {color: palette.text, fontSize: 13, fontWeight: '700'},
  count: {color: palette.muted, fontSize: 10},
  feedCard: {backgroundColor: palette.raised, borderRadius: 10, padding: 11, marginBottom: 8},
  feedTitle: {color: palette.text, fontSize: 12, fontWeight: '700'},
  feedDetail: {color: '#C2C8D1', fontSize: 11, lineHeight: 16, marginTop: 4},
  feedMeta: {color: palette.muted, fontSize: 10, marginTop: 4},
  emptyLine: {color: palette.muted, fontSize: 11, paddingVertical: 7},
  emptyPanel: {flex: 1, minHeight: 250, alignItems: 'center', justifyContent: 'center', padding: 22, backgroundColor: palette.surface, borderRadius: 17, borderWidth: 1, borderColor: palette.border, marginTop: 8},
  emptyTitle: {color: palette.text, fontSize: 17, fontWeight: '700', marginTop: 14, textAlign: 'center'},
  emptyDescription: {color: palette.muted, fontSize: 12, lineHeight: 18, textAlign: 'center', marginTop: 8},
  errorText: {color: palette.danger, fontSize: 12, marginBottom: 12},
  codeMark: {width: 40, height: 40, borderRadius: 12, alignItems: 'center', justifyContent: 'center', backgroundColor: '#202B43'},
  codeMarkText: {color: palette.accent, fontSize: 17, fontWeight: '800'},
  addButton: {width: 38, height: 38, borderRadius: 12, backgroundColor: palette.raised, alignItems: 'center', justifyContent: 'center'},
  addButtonText: {color: palette.text, fontSize: 24, lineHeight: 26},
  loader: {marginTop: 42},
  codeEmptyGlyph: {color: palette.accent, fontSize: 42, fontWeight: '700'},
  primaryAction: {backgroundColor: palette.accent, borderRadius: 11, paddingHorizontal: 15, paddingVertical: 11, alignItems: 'center', justifyContent: 'center', marginTop: 15},
  primaryActionText: {color: '#08111D', fontSize: 12, fontWeight: '800'},
  planSummaryCard: {backgroundColor: palette.surface, borderWidth: 1, borderColor: palette.border, borderRadius: 16, padding: 14, marginBottom: 18},
  planSummaryTop: {flexDirection: 'row', alignItems: 'center', gap: 12},
  planIdentityRow: {flexDirection: 'row', alignItems: 'center', gap: 9},
  planExpiry: {fontSize: 10, color: palette.muted, marginTop: 5},
  planEyebrow: {fontSize: 9, letterSpacing: 1.2, color: palette.muted, fontWeight: '800', marginBottom: 5},
  planSummaryTitle: {fontSize: 15, color: palette.text, fontWeight: '800'},
  planSummaryMeta: {fontSize: 11, color: palette.muted, marginTop: 5},
  planViewButton: {paddingHorizontal: 13, paddingVertical: 9, borderRadius: 10, backgroundColor: '#202B43'},
  planViewButtonText: {fontSize: 11, color: palette.accent, fontWeight: '800'},
  usageTrack: {height: 5, borderRadius: 5, backgroundColor: palette.raised, overflow: 'hidden', marginTop: 14},
  usageFill: {height: 5, borderRadius: 5, backgroundColor: palette.accent},
  planFootnote: {fontSize: 10, lineHeight: 15, color: palette.muted, marginTop: 10},
  planSheet: {maxHeight: '88%', backgroundColor: palette.surface, borderRadius: 18, padding: 18, borderWidth: 1, borderColor: palette.border},
  planOption: {backgroundColor: palette.raised, borderRadius: 13, borderWidth: 1, borderColor: palette.border, padding: 13, marginBottom: 10},
  planOptionHeader: {flexDirection: 'row', alignItems: 'center', gap: 8},
  planOptionTitle: {fontSize: 14, color: palette.text, fontWeight: '800'},
  planOptionPrice: {fontSize: 21, color: palette.text, fontWeight: '800', marginTop: 7},
  planOptionPeriod: {fontSize: 11, color: palette.muted, fontWeight: '500'},
  planAllowance: {fontSize: 10, color: palette.accent, fontWeight: '800'},
  planOptionDescription: {fontSize: 11, lineHeight: 16, color: palette.muted, marginTop: 8},
  planUnavailable: {fontSize: 10, color: palette.muted, marginTop: 12},
  planLegal: {fontSize: 10, lineHeight: 15, color: palette.muted, marginTop: 5},
  projectCard: {flexDirection: 'row', alignItems: 'center', gap: 12, padding: 14, backgroundColor: palette.surface, borderWidth: 1, borderColor: palette.border, borderRadius: 14, marginBottom: 9},
  projectIcon: {width: 40, height: 40, borderRadius: 12, backgroundColor: '#202B43', alignItems: 'center', justifyContent: 'center'},
  projectIconText: {color: palette.accent, fontSize: 14, fontWeight: '800'},
  projectCopy: {flex: 1},
  projectName: {color: palette.text, fontSize: 13, fontWeight: '700'},
  projectMeta: {color: palette.muted, fontSize: 10, marginTop: 5},
  chevron: {color: palette.muted, fontSize: 24},
  modalBackdrop: {flex: 1, backgroundColor: 'rgba(0,0,0,0.66)', justifyContent: 'center', padding: 20},
  dialog: {backgroundColor: palette.surface, borderRadius: 17, borderWidth: 1, borderColor: palette.border, padding: 18},
  dialogTitle: {color: palette.text, fontSize: 17, fontWeight: '800'},
  projectInput: {color: palette.text, backgroundColor: palette.raised, borderRadius: 10, paddingHorizontal: 12, paddingVertical: 12, marginTop: 15},
  dialogActions: {flexDirection: 'row', justifyContent: 'flex-end', alignItems: 'center', gap: 10, marginTop: 8},
  secondaryAction: {paddingHorizontal: 12, paddingVertical: 11, marginTop: 15},
  secondaryActionText: {color: palette.muted, fontSize: 12, fontWeight: '600'},
  disabledAction: {opacity: 0.5},
  projectSheet: {maxHeight: '78%', backgroundColor: palette.surface, borderRadius: 18, padding: 18, borderWidth: 1, borderColor: palette.border},
  sheetHeading: {flexDirection: 'row', alignItems: 'center', marginBottom: 16},
  closeButton: {fontSize: 28, color: palette.muted, paddingHorizontal: 8},
  fileList: {maxHeight: 420},
  fileRow: {flexDirection: 'row', alignItems: 'center', paddingVertical: 10, borderBottomWidth: StyleSheet.hairlineWidth, borderBottomColor: palette.border, gap: 10},
  fileGlyph: {color: palette.accent, fontSize: 18},
  workspaceActions: {marginTop: 18, paddingTop: 14, borderTopWidth: StyleSheet.hairlineWidth, borderTopColor: palette.border},
  generationInput: {minHeight: 78, maxHeight: 150, color: palette.text, backgroundColor: palette.raised, borderWidth: 1, borderColor: palette.border, borderRadius: 11, padding: 11, marginTop: 10, textAlignVertical: 'top'},
  buildButtons: {flexDirection: 'row', gap: 8, marginTop: 4},
  editorSheet: {height: '86%', backgroundColor: palette.surface, borderRadius: 18, padding: 16, borderWidth: 1, borderColor: palette.border},
  codeEditor: {flex: 1, color: palette.text, backgroundColor: '#0B0D11', borderRadius: 10, borderWidth: 1, borderColor: palette.border, padding: 12, marginTop: 10, fontFamily: 'monospace', fontSize: 12, lineHeight: 18},
  fileName: {color: palette.text, fontSize: 12, fontWeight: '600'},
});
 + amount.toFixed(2);
  };

  useEffect(() => { void load(); }, [load]);

  const createProject = useCallback(async () => {
    const name = projectName.trim();
    if (!name || saving) return;
    setSaving(true);
    setError('');
    try {
      await maxApi.createMaxCodeProject(name);
      setProjectName('');
      setCreateOpen(false);
      await load();
    } catch (cause) {
      setError(cause instanceof MaxApiError ? cause.message : cause instanceof Error ? cause.message : 'Could not create this project.');
    } finally {
      setSaving(false);
    }
  }, [load, projectName, saving]);

  const openProject = useCallback(async (project: JsonMap) => {
    const id = textValue(project.id);
    if (!id) return;
    setDetailLoading(true);
    try {
      const detail = await maxApi.maxCodeProject(id);
      const files = Array.isArray(detail.files) ? detail.files.map(mapValue) : [];
      setProjectFiles(files);
      setSelectedProject({...project, ...detail});
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : 'Could not open this project.');
    } finally {
      setDetailLoading(false);
    }
  }, []);

  return (
    <View style={styles.screen}>
      <ScrollView
        contentContainerStyle={styles.screenContent}
        refreshControl={<RefreshControl refreshing={loading} onRefresh={load} tintColor={palette.accent} />}>
        <View style={styles.pageHeading}>
          <View style={styles.codeMark}><Text style={styles.codeMarkText}>{'</>'}</Text></View>
          <View style={styles.pageHeadingCopy}>
            <Text style={styles.pageTitle}>MAX Code</Text>
            <Text style={styles.pageSubtitle}>Your development projects</Text>
          </View>
          <Pressable accessibilityRole="button" accessibilityLabel="Create project"
            style={styles.addButton} onPress={() => setCreateOpen(true)}>
            <Text style={styles.addButtonText}>＋</Text>
          </Pressable>
        </View>

        {error ? <Text style={styles.errorText}>{error}</Text> : null}
        {loading ? <ActivityIndicator color={palette.accent} style={styles.loader} /> : null}
        {!loading && projects.length === 0 ? (
          <View style={styles.emptyPanel}>
            <Text style={styles.codeEmptyGlyph}>{'</>'}</Text>
            <Text style={styles.emptyTitle}>No projects yet</Text>
            <Text style={styles.emptyDescription}>Create a project to start building with MAX Code.</Text>
            <Pressable style={styles.primaryAction} onPress={() => setCreateOpen(true)}>
              <Text style={styles.primaryActionText}>Create project</Text>
            </Pressable>
          </View>
        ) : null}

        {projects.map((project, index) => (
          <Pressable key={textValue(project.id, String(index))} onPress={() => void openProject(project)}
            style={styles.projectCard}>
            <View style={styles.projectIcon}><Text style={styles.projectIconText}>{'</>'}</Text></View>
            <View style={styles.projectCopy}>
              <Text style={styles.projectName}>{textValue(project.name, 'Untitled project')}</Text>
              <Text style={styles.projectMeta}>
                {textValue(project.fileCount, '0')} files · Updated {textValue(project.lastActivityAt ?? project.updatedAt, 'recently')}
              </Text>
            </View>
            <Text style={styles.chevron}>›</Text>
          </Pressable>
        ))}
      </ScrollView>

      <Modal visible={createOpen} transparent animationType="fade" onRequestClose={() => setCreateOpen(false)}>
        <View style={styles.modalBackdrop}>
          <View style={styles.dialog}>
            <Text style={styles.dialogTitle}>New MAX Code project</Text>
            <TextInput value={projectName} onChangeText={setProjectName}
              placeholder="Project name" placeholderTextColor={palette.muted}
              maxLength={100} autoFocus style={styles.projectInput} />
            <View style={styles.dialogActions}>
              <Pressable onPress={() => setCreateOpen(false)} style={styles.secondaryAction}>
                <Text style={styles.secondaryActionText}>Cancel</Text>
              </Pressable>
              <Pressable disabled={!projectName.trim() || saving} onPress={() => void createProject()}
                style={[styles.primaryAction, (!projectName.trim() || saving) && styles.disabledAction]}>
                {saving ? <ActivityIndicator color="#08111D" /> : <Text style={styles.primaryActionText}>Create</Text>}
              </Pressable>
            </View>
          </View>
        </View>
      </Modal>

      <Modal visible={selectedProject !== null} transparent animationType="slide"
        onRequestClose={() => setSelectedProject(null)}>
        <View style={styles.modalBackdrop}>
          <View style={styles.projectSheet}>
            <View style={styles.sheetHeading}>
              <View style={styles.projectCopy}>
                <Text style={styles.dialogTitle}>{textValue(selectedProject?.name, 'Project')}</Text>
                <Text style={styles.pageSubtitle}>{projectFiles.length} project files</Text>
              </View>
              <Pressable onPress={() => setSelectedProject(null)}><Text style={styles.closeButton}>×</Text></Pressable>
            </View>
            {detailLoading ? <ActivityIndicator color={palette.accent} /> : null}
            {projectFiles.length === 0 ? <EmptyLine>No source files have been added yet.</EmptyLine> :
              <ScrollView style={styles.fileList}>
                {projectFiles.slice(0, 50).map((file, index) => (
                  <View key={textValue(file.id, String(index))} style={styles.fileRow}>
                    <Text style={styles.fileGlyph}>▤</Text>
                    <View style={styles.projectCopy}>
                      <Text style={styles.fileName}>{textValue(file.path, 'Project file')}</Text>
                      <Text style={styles.feedMeta}>{textValue(file.mimeType)}</Text>
                    </View>
                  </View>
                ))}
              </ScrollView>}
          </View>
        </View>
      </Modal>
    </View>
  );
}

const styles = StyleSheet.create({
  screen: {flex: 1, backgroundColor: palette.background},
  screenContent: {paddingHorizontal: 16, paddingTop: 18, paddingBottom: 30, flexGrow: 1},
  pageHeading: {flexDirection: 'row', alignItems: 'center', gap: 12, marginBottom: 18},
  pageHeadingCopy: {flex: 1},
  pageTitle: {color: palette.text, fontSize: 21, fontWeight: '800'},
  pageSubtitle: {color: palette.muted, fontSize: 12, marginTop: 4},
  schoolPanel: {backgroundColor: palette.surface, borderWidth: 1, borderColor: palette.border, borderRadius: 17, padding: 14, marginBottom: 15},
  schoolHeading: {flexDirection: 'row', alignItems: 'center', marginBottom: 18, gap: 11},
  schoolLogo: {width: 42, height: 42, borderRadius: 10},
  schoolLogoFallback: {width: 42, height: 42, alignItems: 'center', justifyContent: 'center'},
  schoolHeadingCopy: {flex: 1},
  schoolName: {color: palette.text, fontSize: 15, fontWeight: '700'},
  schoolRole: {color: palette.muted, fontSize: 10, marginTop: 3},
  verifiedMark: {color: palette.accent, fontSize: 19, fontWeight: '800'},
  sectionHeading: {flexDirection: 'row', alignItems: 'center', gap: 8, marginTop: 12, marginBottom: 8},
  sectionTitle: {color: palette.text, fontSize: 13, fontWeight: '700'},
  count: {color: palette.muted, fontSize: 10},
  feedCard: {backgroundColor: palette.raised, borderRadius: 10, padding: 11, marginBottom: 8},
  feedTitle: {color: palette.text, fontSize: 12, fontWeight: '700'},
  feedDetail: {color: '#C2C8D1', fontSize: 11, lineHeight: 16, marginTop: 4},
  feedMeta: {color: palette.muted, fontSize: 10, marginTop: 4},
  emptyLine: {color: palette.muted, fontSize: 11, paddingVertical: 7},
  emptyPanel: {flex: 1, minHeight: 250, alignItems: 'center', justifyContent: 'center', padding: 22, backgroundColor: palette.surface, borderRadius: 17, borderWidth: 1, borderColor: palette.border, marginTop: 8},
  emptyTitle: {color: palette.text, fontSize: 17, fontWeight: '700', marginTop: 14, textAlign: 'center'},
  emptyDescription: {color: palette.muted, fontSize: 12, lineHeight: 18, textAlign: 'center', marginTop: 8},
  errorText: {color: palette.danger, fontSize: 12, marginBottom: 12},
  codeMark: {width: 40, height: 40, borderRadius: 12, alignItems: 'center', justifyContent: 'center', backgroundColor: '#202B43'},
  codeMarkText: {color: palette.accent, fontSize: 17, fontWeight: '800'},
  addButton: {width: 38, height: 38, borderRadius: 12, backgroundColor: palette.raised, alignItems: 'center', justifyContent: 'center'},
  addButtonText: {color: palette.text, fontSize: 24, lineHeight: 26},
  loader: {marginTop: 42},
  codeEmptyGlyph: {color: palette.accent, fontSize: 42, fontWeight: '700'},
  primaryAction: {backgroundColor: palette.accent, borderRadius: 11, paddingHorizontal: 15, paddingVertical: 11, alignItems: 'center', justifyContent: 'center', marginTop: 15},
  primaryActionText: {color: '#08111D', fontSize: 12, fontWeight: '800'},
  projectCard: {flexDirection: 'row', alignItems: 'center', gap: 12, padding: 14, backgroundColor: palette.surface, borderWidth: 1, borderColor: palette.border, borderRadius: 14, marginBottom: 9},
  projectIcon: {width: 40, height: 40, borderRadius: 12, backgroundColor: '#202B43', alignItems: 'center', justifyContent: 'center'},
  projectIconText: {color: palette.accent, fontSize: 14, fontWeight: '800'},
  projectCopy: {flex: 1},
  projectName: {color: palette.text, fontSize: 13, fontWeight: '700'},
  projectMeta: {color: palette.muted, fontSize: 10, marginTop: 5},
  chevron: {color: palette.muted, fontSize: 24},
  modalBackdrop: {flex: 1, backgroundColor: 'rgba(0,0,0,0.66)', justifyContent: 'center', padding: 20},
  dialog: {backgroundColor: palette.surface, borderRadius: 17, borderWidth: 1, borderColor: palette.border, padding: 18},
  dialogTitle: {color: palette.text, fontSize: 17, fontWeight: '800'},
  projectInput: {color: palette.text, backgroundColor: palette.raised, borderRadius: 10, paddingHorizontal: 12, paddingVertical: 12, marginTop: 15},
  dialogActions: {flexDirection: 'row', justifyContent: 'flex-end', alignItems: 'center', gap: 10, marginTop: 8},
  secondaryAction: {paddingHorizontal: 12, paddingVertical: 11, marginTop: 15},
  secondaryActionText: {color: palette.muted, fontSize: 12, fontWeight: '600'},
  disabledAction: {opacity: 0.5},
  projectSheet: {maxHeight: '78%', backgroundColor: palette.surface, borderRadius: 18, padding: 18, borderWidth: 1, borderColor: palette.border},
  sheetHeading: {flexDirection: 'row', alignItems: 'center', marginBottom: 16},
  closeButton: {fontSize: 28, color: palette.muted, paddingHorizontal: 8},
  fileList: {maxHeight: 420},
  fileRow: {flexDirection: 'row', alignItems: 'center', paddingVertical: 10, borderBottomWidth: StyleSheet.hairlineWidth, borderBottomColor: palette.border, gap: 10},
  fileGlyph: {color: palette.accent, fontSize: 18},
  fileName: {color: palette.text, fontSize: 12, fontWeight: '600'},
});
 + amount.toLocaleString('en-US', {maximumFractionDigits: 2});
  };

  useEffect(() => { void load(); }, [load]);

  const createProject = useCallback(async () => {
    const name = projectName.trim();
    if (!name || saving) return;
    setSaving(true);
    setError('');
    try {
      await maxApi.createMaxCodeProject(name);
      setProjectName('');
      setCreateOpen(false);
      await load();
    } catch (cause) {
      setError(cause instanceof MaxApiError ? cause.message : cause instanceof Error ? cause.message : 'Could not create this project.');
    } finally {
      setSaving(false);
    }
  }, [load, projectName, saving]);

  const openProject = useCallback(async (project: JsonMap) => {
    const id = textValue(project.id);
    if (!id) return;
    setDetailLoading(true);
    try {
      const [detail, nextGenerationJobs, nextBuildJobs] = await Promise.all([
        maxApi.maxCodeProject(id),
        maxApi.maxCodeGenerationJobs(id).catch(() => []),
        maxApi.maxCodeBuildHistory(id).catch(() => []),
      ]);
      const files = Array.isArray(detail.files) ? detail.files.map(mapValue) : [];
      setProjectFiles(files);
      setGenerationJobs(nextGenerationJobs);
      setBuildJobs(nextBuildJobs);
      setSelectedProject({...project, ...detail});
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : 'Could not open this project.');
    } finally {
      setDetailLoading(false);
    }
  }, []);

  const openProjectFile = useCallback(async (file: JsonMap) => {
    const projectId = textValue(selectedProject?.id);
    const fileId = textValue(file.id);
    if (!projectId || !fileId) return;
    setFileLoading(true);
    try {
      const fullFile = await maxApi.maxCodeProjectFile(projectId, fileId);
      setEditingFile(fullFile);
      setEditingPath(textValue(fullFile.path));
      setEditingContent(textValue(fullFile.content));
      setFileEditorOpen(true);
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : 'Could not open this source file.');
    } finally {
      setFileLoading(false);
    }
  }, [selectedProject]);

  const saveProjectFile = useCallback(async () => {
    const projectId = textValue(selectedProject?.id);
    if (!projectId || !editingPath.trim() || fileSaving) return;
    setFileSaving(true);
    try {
      await maxApi.saveMaxCodeProjectFile(projectId, {
        path: editingPath.trim(),
        content: editingContent,
        mimeType: textValue(editingFile?.mimeType) || undefined,
      });
      const detail = await maxApi.maxCodeProject(projectId);
      setProjectFiles(Array.isArray(detail.files) ? detail.files.map(mapValue) : []);
      setFileEditorOpen(false);
      setEditingFile(null);
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : 'Could not save this source file.');
    } finally {
      setFileSaving(false);
    }
  }, [editingContent, editingFile, editingPath, fileSaving, selectedProject]);

  const runProjectGeneration = useCallback(async () => {
    const projectId = textValue(selectedProject?.id);
    const prompt = generationPrompt.trim();
    if (!projectId || !prompt || generationBusy) return;
    setGenerationBusy(true);
    setError('');
    try {
      await maxApi.generateMaxCodeProjectTask(projectId, prompt, true);
      setGenerationPrompt('');
      setGenerationJobs(await maxApi.maxCodeGenerationJobs(projectId));
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : 'Could not start the MAX Code task.');
    } finally {
      setGenerationBusy(false);
    }
  }, [generationBusy, generationPrompt, selectedProject]);

  const startAndroidBuild = useCallback(async (format: 'APK' | 'AAB') => {
    const projectId = textValue(selectedProject?.id);
    if (!projectId || buildBusy) return;
    setBuildBusy(true);
    setError('');
    try {
      await maxApi.startMaxCodeAndroidBuild(projectId, format);
      setBuildJobs(await maxApi.maxCodeBuildHistory(projectId));
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : 'Could not queue the Android build.');
    } finally {
      setBuildBusy(false);
    }
  }, [buildBusy, selectedProject]);

  return (
    <View style={styles.screen}>
      <ScrollView
        contentContainerStyle={styles.screenContent}
        refreshControl={<RefreshControl refreshing={loading} onRefresh={load} tintColor={palette.accent} />}>
        <View style={styles.pageHeading}>
          <View style={styles.codeMark}><Text style={styles.codeMarkText}>{'</>'}</Text></View>
          <View style={styles.pageHeadingCopy}>
            <Text style={styles.pageTitle}>MAX Code</Text>
            <Text style={styles.pageSubtitle}>Your development projects</Text>
          </View>
          <Pressable accessibilityRole="button" accessibilityLabel="Create project"
            style={styles.addButton} onPress={() => setCreateOpen(true)}>
            <Text style={styles.addButtonText}>＋</Text>
          </Pressable>
        </View>

        <View style={styles.planSummaryCard}>
          <View style={styles.planSummaryTop}>
            <View style={styles.projectCopy}>
              <Text style={styles.planEyebrow}>YOUR MAX CODE PLAN</Text>
              <Text style={styles.planSummaryTitle}>
                {catalog?.maxOneIncluded === true ? 'Included with MAX One' : activeSubscription.status ? 'MAX Code · ' + textValue(activeSubscription.status).replace(/_/g, ' ').toLowerCase() : 'MAX Code access'}
              </Text>
              <Text style={styles.planSummaryMeta}>
                {usageLimit > 0 ? usageUsed.toLocaleString() + ' of ' + usageLimit.toLocaleString() + ' monthly requests used' : 'Your coding usage and subscription are managed by MAX Auth.'}
              </Text>
            </View>
            <Pressable accessibilityRole="button" onPress={() => setPlanOpen(true)} style={styles.planViewButton}>
              <Text style={styles.planViewButtonText}>Plans</Text>
            </Pressable>
          </View>
          {usageLimit > 0 ? (
            <View style={styles.usageTrack}><View style={[styles.usageFill, {width: usagePercent + '%'}]} /></View>
          ) : null}
          <Text style={styles.planFootnote}>
            {catalog?.maxOneIncluded === true ? 'No separate MAX Code subscription is required.' : activeSubscription.status ? 'Billing and cancellation are controlled securely by MAX Auth.' : 'Choose a plan to activate your MAX Code allowance.'}
          </Text>
        </View>

        {error ? <Text style={styles.errorText}>{error}</Text> : null}
        {loading ? <ActivityIndicator color={palette.accent} style={styles.loader} /> : null}
        {!loading && projects.length === 0 ? (
          <View style={styles.emptyPanel}>
            <Text style={styles.codeEmptyGlyph}>{'</>'}</Text>
            <Text style={styles.emptyTitle}>No projects yet</Text>
            <Text style={styles.emptyDescription}>Create a project to start building with MAX Code.</Text>
            <Pressable style={styles.primaryAction} onPress={() => setCreateOpen(true)}>
              <Text style={styles.primaryActionText}>Create project</Text>
            </Pressable>
          </View>
        ) : null}

        {projects.map((project, index) => (
          <Pressable key={textValue(project.id, String(index))} onPress={() => void openProject(project)}
            style={styles.projectCard}>
            <View style={styles.projectIcon}><Text style={styles.projectIconText}>{'</>'}</Text></View>
            <View style={styles.projectCopy}>
              <Text style={styles.projectName}>{textValue(project.name, 'Untitled project')}</Text>
              <Text style={styles.projectMeta}>
                {textValue(project.fileCount, '0')} files · Updated {textValue(project.lastActivityAt ?? project.updatedAt, 'recently')}
              </Text>
            </View>
            <Text style={styles.chevron}>›</Text>
          </Pressable>
        ))}
      </ScrollView>

      <Modal visible={createOpen} transparent animationType="fade" onRequestClose={() => setCreateOpen(false)}>
        <View style={styles.modalBackdrop}>
          <View style={styles.dialog}>
            <Text style={styles.dialogTitle}>New MAX Code project</Text>
            <TextInput value={projectName} onChangeText={setProjectName}
              placeholder="Project name" placeholderTextColor={palette.muted}
              maxLength={100} autoFocus style={styles.projectInput} />
            <View style={styles.dialogActions}>
              <Pressable onPress={() => setCreateOpen(false)} style={styles.secondaryAction}>
                <Text style={styles.secondaryActionText}>Cancel</Text>
              </Pressable>
              <Pressable disabled={!projectName.trim() || saving} onPress={() => void createProject()}
                style={[styles.primaryAction, (!projectName.trim() || saving) && styles.disabledAction]}>
                {saving ? <ActivityIndicator color="#08111D" /> : <Text style={styles.primaryActionText}>Create</Text>}
              </Pressable>
            </View>
          </View>
        </View>
      </Modal>

      <Modal visible={planOpen} transparent animationType="slide" onRequestClose={() => setPlanOpen(false)}>
        <View style={styles.modalBackdrop}>
          <View style={styles.planSheet}>
            <View style={styles.sheetHeading}>
              <View style={styles.projectCopy}>
                <Text style={styles.dialogTitle}>MAX Code plans</Text>
                <Text style={styles.pageSubtitle}>Secure subscriptions powered by MAX Auth</Text>
              </View>
              <Pressable accessibilityRole="button" accessibilityLabel="Close plans" onPress={() => setPlanOpen(false)}>
                <Text style={styles.closeButton}>×</Text>
              </Pressable>
            </View>
            {catalog?.maxOneIncluded === true ? (
              <View style={styles.planOption}>
                <Text style={styles.planOptionTitle}>MAX One</Text>
                <Text style={styles.planOptionPrice}>Included</Text>
                <Text style={styles.planOptionDescription}>MAX Code access is already included with your MAX One subscription.</Text>
              </View>
            ) : (
              products.map((product, index) => {
                const code = textValue(product.code);
                const available = product.available === true;
                return (
                  <View key={code || String(index)} style={styles.planOption}>
                    <View style={styles.planOptionHeader}>
                      <View style={styles.projectCopy}>
                        <Text style={styles.planOptionTitle}>{textValue(product.name, code === 'ADDON' ? 'MAX Code add-on' : 'MAX Code')}</Text>
                        <Text style={styles.planOptionPrice}>{formatPrice(product.price)}<Text style={styles.planOptionPeriod}> / month</Text></Text>
                      </View>
                      <Text style={styles.planAllowance}>{Number(product.allowance || 0).toLocaleString()} requests</Text>
                    </View>
                    <Text style={styles.planOptionDescription}>
                      {code === 'ADDON' ? 'For eligible Student, Plus, Pro and Ultra subscriptions.' : 'Standalone MAX Code access, independent of your main MAX plan.'}
                    </Text>
                    {available ? (
                      <Pressable disabled={Boolean(checkoutBusy)} onPress={() => void startCheckout(code === 'ADDON' ? 'ADDON' : 'STANDALONE')}
                        style={[styles.primaryAction, checkoutBusy && styles.disabledAction]}>
                        {checkoutBusy === code ? <ActivityIndicator color="#08111D" /> : <Text style={styles.primaryActionText}>Continue to secure checkout</Text>}
                      </Pressable>
                    ) : (
                      <Text style={styles.planUnavailable}>{activeSubscription.status ? 'An active or pending MAX Code subscription already exists.' : 'This option is not available for your current MAX plan.'}</Text>
                    )}
                  </View>
                );
              })
            )}
            <Text style={styles.planLegal}>Prices and eligibility are supplied by MAX Auth for your account region. Payments are verified by the billing provider; access is not granted by the app itself.</Text>
          </View>
        </View>
      </Modal>

      <Modal visible={selectedProject !== null} transparent animationType="slide"
        onRequestClose={() => setSelectedProject(null)}>
        <View style={styles.modalBackdrop}>
          <View style={styles.projectSheet}>
            <View style={styles.sheetHeading}>
              <View style={styles.projectCopy}>
                <Text style={styles.dialogTitle}>{textValue(selectedProject?.name, 'Project')}</Text>
                <Text style={styles.pageSubtitle}>{projectFiles.length} project files</Text>
              </View>
              <Pressable onPress={() => setSelectedProject(null)}><Text style={styles.closeButton}>×</Text></Pressable>
            </View>
            {detailLoading || fileLoading ? <ActivityIndicator color={palette.accent} /> : null}
            {projectFiles.length === 0 ? <EmptyLine>No source files have been added yet. Ask MAX to create files or add a source file from the editor.</EmptyLine> :
              <ScrollView style={styles.fileList}>
                {projectFiles.slice(0, 50).map((file, index) => (
                  <Pressable key={textValue(file.id, String(index))} style={styles.fileRow} onPress={() => void openProjectFile(file)}>
                    <Text style={styles.fileGlyph}>▤</Text>
                    <View style={styles.projectCopy}>
                      <Text style={styles.fileName}>{textValue(file.path, 'Project file')}</Text>
                      <Text style={styles.feedMeta}>{textValue(file.mimeType)}</Text>
                    </View>
                    <Text style={styles.chevron}>›</Text>
                  </Pressable>
                ))}
              </ScrollView>}
            <View style={styles.workspaceActions}>
              <Text style={styles.sectionTitle}>Ask MAX to work on this project</Text>
              <TextInput value={generationPrompt} onChangeText={setGenerationPrompt}
                placeholder="Describe the feature, fix or change you want…"
                placeholderTextColor={palette.muted} multiline style={styles.generationInput} />
              <Pressable disabled={!generationPrompt.trim() || generationBusy}
                onPress={() => void runProjectGeneration()}
                style={[styles.primaryAction, (!generationPrompt.trim() || generationBusy) && styles.disabledAction]}>
                {generationBusy ? <ActivityIndicator color="#08111D" /> : <Text style={styles.primaryActionText}>Start MAX Code task</Text>}
              </Pressable>
            </View>
            {generationJobs.length ? (
              <View style={styles.workspaceActions}>
                <Text style={styles.sectionTitle}>Recent coding tasks</Text>
                {generationJobs.slice(0, 3).map((job, index) => (
                  <FeedCard key={textValue(job.id, String(index))}
                    title={textValue(job.stage, textValue(job.status, 'MAX Code task'))}
                    detail={textValue(job.summary, textValue(job.errorMessage))}
                    meta={textValue(job.status) + (typeof job.progress === 'number' ? ' · ' + job.progress + '%' : '')} />
                ))}
              </View>
            ) : null}
            <View style={styles.workspaceActions}>
              <Text style={styles.sectionTitle}>Android builds</Text>
              <Text style={styles.feedMeta}>Builds are queued on MAX's isolated build workers. A compatible Android or Flutter project is required.</Text>
              <View style={styles.buildButtons}>
                <Pressable disabled={buildBusy} style={[styles.secondaryAction, buildBusy && styles.disabledAction]} onPress={() => void startAndroidBuild('APK')}>
                  <Text style={styles.secondaryActionText}>Build APK</Text>
                </Pressable>
                <Pressable disabled={buildBusy} style={[styles.secondaryAction, buildBusy && styles.disabledAction]} onPress={() => void startAndroidBuild('AAB')}>
                  <Text style={styles.secondaryActionText}>Build AAB</Text>
                </Pressable>
              </View>
              {buildJobs.slice(0, 3).map((job, index) => (
                <FeedCard key={textValue(job.id, String(index))}
                  title={textValue(job.format, 'Android build') + ' · ' + textValue(job.status)}
                  detail={textValue(job.stage, textValue(job.errorMessage))}
                  meta={typeof job.progress === 'number' ? job.progress + '%' : textValue(job.createdAt)} />
              ))}
            </View>
          </View>
        </View>
      </Modal>

      <Modal visible={fileEditorOpen} transparent animationType="slide" onRequestClose={() => setFileEditorOpen(false)}>
        <View style={styles.modalBackdrop}>
          <View style={styles.editorSheet}>
            <View style={styles.sheetHeading}>
              <Text style={styles.dialogTitle}>Project file</Text>
              <Pressable onPress={() => setFileEditorOpen(false)}><Text style={styles.closeButton}>×</Text></Pressable>
            </View>
            <TextInput value={editingPath} onChangeText={setEditingPath}
              placeholder="src/index.ts" placeholderTextColor={palette.muted} style={styles.projectInput} />
            <TextInput value={editingContent} onChangeText={setEditingContent}
              multiline textAlignVertical="top" autoCapitalize="none" autoCorrect={false}
              style={styles.codeEditor} placeholder="Write your source code…" placeholderTextColor={palette.muted} />
            <Pressable disabled={fileSaving || !editingPath.trim()} onPress={() => void saveProjectFile()}
              style={[styles.primaryAction, (fileSaving || !editingPath.trim()) && styles.disabledAction]}>
              {fileSaving ? <ActivityIndicator color="#08111D" /> : <Text style={styles.primaryActionText}>Save file</Text>}
            </Pressable>
          </View>
        </View>
      </Modal>
    </View>
  );
}

const styles = StyleSheet.create({
  screen: {flex: 1, backgroundColor: palette.background},
  screenContent: {paddingHorizontal: 16, paddingTop: 18, paddingBottom: 30, flexGrow: 1},
  pageHeading: {flexDirection: 'row', alignItems: 'center', gap: 12, marginBottom: 18},
  pageHeadingCopy: {flex: 1},
  pageTitle: {color: palette.text, fontSize: 21, fontWeight: '800'},
  pageSubtitle: {color: palette.muted, fontSize: 12, marginTop: 4},
  schoolPanel: {backgroundColor: palette.surface, borderWidth: 1, borderColor: palette.border, borderRadius: 17, padding: 14, marginBottom: 15},
  schoolHeading: {flexDirection: 'row', alignItems: 'center', marginBottom: 18, gap: 11},
  schoolLogo: {width: 42, height: 42, borderRadius: 10},
  schoolLogoFallback: {width: 42, height: 42, alignItems: 'center', justifyContent: 'center'},
  schoolHeadingCopy: {flex: 1},
  schoolName: {color: palette.text, fontSize: 15, fontWeight: '700'},
  schoolRole: {color: palette.muted, fontSize: 10, marginTop: 3},
  verifiedMark: {color: palette.accent, fontSize: 19, fontWeight: '800'},
  sectionHeading: {flexDirection: 'row', alignItems: 'center', gap: 8, marginTop: 12, marginBottom: 8},
  sectionTitle: {color: palette.text, fontSize: 13, fontWeight: '700'},
  count: {color: palette.muted, fontSize: 10},
  feedCard: {backgroundColor: palette.raised, borderRadius: 10, padding: 11, marginBottom: 8},
  feedTitle: {color: palette.text, fontSize: 12, fontWeight: '700'},
  feedDetail: {color: '#C2C8D1', fontSize: 11, lineHeight: 16, marginTop: 4},
  feedMeta: {color: palette.muted, fontSize: 10, marginTop: 4},
  emptyLine: {color: palette.muted, fontSize: 11, paddingVertical: 7},
  emptyPanel: {flex: 1, minHeight: 250, alignItems: 'center', justifyContent: 'center', padding: 22, backgroundColor: palette.surface, borderRadius: 17, borderWidth: 1, borderColor: palette.border, marginTop: 8},
  emptyTitle: {color: palette.text, fontSize: 17, fontWeight: '700', marginTop: 14, textAlign: 'center'},
  emptyDescription: {color: palette.muted, fontSize: 12, lineHeight: 18, textAlign: 'center', marginTop: 8},
  errorText: {color: palette.danger, fontSize: 12, marginBottom: 12},
  codeMark: {width: 40, height: 40, borderRadius: 12, alignItems: 'center', justifyContent: 'center', backgroundColor: '#202B43'},
  codeMarkText: {color: palette.accent, fontSize: 17, fontWeight: '800'},
  addButton: {width: 38, height: 38, borderRadius: 12, backgroundColor: palette.raised, alignItems: 'center', justifyContent: 'center'},
  addButtonText: {color: palette.text, fontSize: 24, lineHeight: 26},
  loader: {marginTop: 42},
  codeEmptyGlyph: {color: palette.accent, fontSize: 42, fontWeight: '700'},
  primaryAction: {backgroundColor: palette.accent, borderRadius: 11, paddingHorizontal: 15, paddingVertical: 11, alignItems: 'center', justifyContent: 'center', marginTop: 15},
  primaryActionText: {color: '#08111D', fontSize: 12, fontWeight: '800'},
  planSummaryCard: {backgroundColor: palette.surface, borderWidth: 1, borderColor: palette.border, borderRadius: 16, padding: 14, marginBottom: 18},
  planSummaryTop: {flexDirection: 'row', alignItems: 'center', gap: 12},
  planEyebrow: {fontSize: 9, letterSpacing: 1.2, color: palette.muted, fontWeight: '800', marginBottom: 5},
  planSummaryTitle: {fontSize: 15, color: palette.text, fontWeight: '800'},
  planSummaryMeta: {fontSize: 11, color: palette.muted, marginTop: 5},
  planViewButton: {paddingHorizontal: 13, paddingVertical: 9, borderRadius: 10, backgroundColor: '#202B43'},
  planViewButtonText: {fontSize: 11, color: palette.accent, fontWeight: '800'},
  usageTrack: {height: 5, borderRadius: 5, backgroundColor: palette.raised, overflow: 'hidden', marginTop: 14},
  usageFill: {height: 5, borderRadius: 5, backgroundColor: palette.accent},
  planFootnote: {fontSize: 10, lineHeight: 15, color: palette.muted, marginTop: 10},
  planSheet: {maxHeight: '88%', backgroundColor: palette.surface, borderRadius: 18, padding: 18, borderWidth: 1, borderColor: palette.border},
  planOption: {backgroundColor: palette.raised, borderRadius: 13, borderWidth: 1, borderColor: palette.border, padding: 13, marginBottom: 10},
  planOptionHeader: {flexDirection: 'row', alignItems: 'center', gap: 8},
  planOptionTitle: {fontSize: 14, color: palette.text, fontWeight: '800'},
  planOptionPrice: {fontSize: 21, color: palette.text, fontWeight: '800', marginTop: 7},
  planOptionPeriod: {fontSize: 11, color: palette.muted, fontWeight: '500'},
  planAllowance: {fontSize: 10, color: palette.accent, fontWeight: '800'},
  planOptionDescription: {fontSize: 11, lineHeight: 16, color: palette.muted, marginTop: 8},
  planUnavailable: {fontSize: 10, color: palette.muted, marginTop: 12},
  planLegal: {fontSize: 10, lineHeight: 15, color: palette.muted, marginTop: 5},
  projectCard: {flexDirection: 'row', alignItems: 'center', gap: 12, padding: 14, backgroundColor: palette.surface, borderWidth: 1, borderColor: palette.border, borderRadius: 14, marginBottom: 9},
  projectIcon: {width: 40, height: 40, borderRadius: 12, backgroundColor: '#202B43', alignItems: 'center', justifyContent: 'center'},
  projectIconText: {color: palette.accent, fontSize: 14, fontWeight: '800'},
  projectCopy: {flex: 1},
  projectName: {color: palette.text, fontSize: 13, fontWeight: '700'},
  projectMeta: {color: palette.muted, fontSize: 10, marginTop: 5},
  chevron: {color: palette.muted, fontSize: 24},
  modalBackdrop: {flex: 1, backgroundColor: 'rgba(0,0,0,0.66)', justifyContent: 'center', padding: 20},
  dialog: {backgroundColor: palette.surface, borderRadius: 17, borderWidth: 1, borderColor: palette.border, padding: 18},
  dialogTitle: {color: palette.text, fontSize: 17, fontWeight: '800'},
  projectInput: {color: palette.text, backgroundColor: palette.raised, borderRadius: 10, paddingHorizontal: 12, paddingVertical: 12, marginTop: 15},
  dialogActions: {flexDirection: 'row', justifyContent: 'flex-end', alignItems: 'center', gap: 10, marginTop: 8},
  secondaryAction: {paddingHorizontal: 12, paddingVertical: 11, marginTop: 15},
  secondaryActionText: {color: palette.muted, fontSize: 12, fontWeight: '600'},
  disabledAction: {opacity: 0.5},
  projectSheet: {maxHeight: '78%', backgroundColor: palette.surface, borderRadius: 18, padding: 18, borderWidth: 1, borderColor: palette.border},
  sheetHeading: {flexDirection: 'row', alignItems: 'center', marginBottom: 16},
  closeButton: {fontSize: 28, color: palette.muted, paddingHorizontal: 8},
  fileList: {maxHeight: 420},
  fileRow: {flexDirection: 'row', alignItems: 'center', paddingVertical: 10, borderBottomWidth: StyleSheet.hairlineWidth, borderBottomColor: palette.border, gap: 10},
  fileGlyph: {color: palette.accent, fontSize: 18},
  workspaceActions: {marginTop: 18, paddingTop: 14, borderTopWidth: StyleSheet.hairlineWidth, borderTopColor: palette.border},
  generationInput: {minHeight: 78, maxHeight: 150, color: palette.text, backgroundColor: palette.raised, borderWidth: 1, borderColor: palette.border, borderRadius: 11, padding: 11, marginTop: 10, textAlignVertical: 'top'},
  buildButtons: {flexDirection: 'row', gap: 8, marginTop: 4},
  editorSheet: {height: '86%', backgroundColor: palette.surface, borderRadius: 18, padding: 16, borderWidth: 1, borderColor: palette.border},
  codeEditor: {flex: 1, color: palette.text, backgroundColor: '#0B0D11', borderRadius: 10, borderWidth: 1, borderColor: palette.border, padding: 12, marginTop: 10, fontFamily: 'monospace', fontSize: 12, lineHeight: 18},
  fileName: {color: palette.text, fontSize: 12, fontWeight: '600'},
});
 + amount.toFixed(2);
  };

  useEffect(() => { void load(); }, [load]);

  const createProject = useCallback(async () => {
    const name = projectName.trim();
    if (!name || saving) return;
    setSaving(true);
    setError('');
    try {
      await maxApi.createMaxCodeProject(name);
      setProjectName('');
      setCreateOpen(false);
      await load();
    } catch (cause) {
      setError(cause instanceof MaxApiError ? cause.message : cause instanceof Error ? cause.message : 'Could not create this project.');
    } finally {
      setSaving(false);
    }
  }, [load, projectName, saving]);

  const openProject = useCallback(async (project: JsonMap) => {
    const id = textValue(project.id);
    if (!id) return;
    setDetailLoading(true);
    try {
      const detail = await maxApi.maxCodeProject(id);
      const files = Array.isArray(detail.files) ? detail.files.map(mapValue) : [];
      setProjectFiles(files);
      setSelectedProject({...project, ...detail});
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : 'Could not open this project.');
    } finally {
      setDetailLoading(false);
    }
  }, []);

  return (
    <View style={styles.screen}>
      <ScrollView
        contentContainerStyle={styles.screenContent}
        refreshControl={<RefreshControl refreshing={loading} onRefresh={load} tintColor={palette.accent} />}>
        <View style={styles.pageHeading}>
          <View style={styles.codeMark}><Text style={styles.codeMarkText}>{'</>'}</Text></View>
          <View style={styles.pageHeadingCopy}>
            <Text style={styles.pageTitle}>MAX Code</Text>
            <Text style={styles.pageSubtitle}>Your development projects</Text>
          </View>
          <Pressable accessibilityRole="button" accessibilityLabel="Create project"
            style={styles.addButton} onPress={() => setCreateOpen(true)}>
            <Text style={styles.addButtonText}>＋</Text>
          </Pressable>
        </View>

        {error ? <Text style={styles.errorText}>{error}</Text> : null}
        {loading ? <ActivityIndicator color={palette.accent} style={styles.loader} /> : null}
        {!loading && projects.length === 0 ? (
          <View style={styles.emptyPanel}>
            <Text style={styles.codeEmptyGlyph}>{'</>'}</Text>
            <Text style={styles.emptyTitle}>No projects yet</Text>
            <Text style={styles.emptyDescription}>Create a project to start building with MAX Code.</Text>
            <Pressable style={styles.primaryAction} onPress={() => setCreateOpen(true)}>
              <Text style={styles.primaryActionText}>Create project</Text>
            </Pressable>
          </View>
        ) : null}

        {projects.map((project, index) => (
          <Pressable key={textValue(project.id, String(index))} onPress={() => void openProject(project)}
            style={styles.projectCard}>
            <View style={styles.projectIcon}><Text style={styles.projectIconText}>{'</>'}</Text></View>
            <View style={styles.projectCopy}>
              <Text style={styles.projectName}>{textValue(project.name, 'Untitled project')}</Text>
              <Text style={styles.projectMeta}>
                {textValue(project.fileCount, '0')} files · Updated {textValue(project.lastActivityAt ?? project.updatedAt, 'recently')}
              </Text>
            </View>
            <Text style={styles.chevron}>›</Text>
          </Pressable>
        ))}
      </ScrollView>

      <Modal visible={createOpen} transparent animationType="fade" onRequestClose={() => setCreateOpen(false)}>
        <View style={styles.modalBackdrop}>
          <View style={styles.dialog}>
            <Text style={styles.dialogTitle}>New MAX Code project</Text>
            <TextInput value={projectName} onChangeText={setProjectName}
              placeholder="Project name" placeholderTextColor={palette.muted}
              maxLength={100} autoFocus style={styles.projectInput} />
            <View style={styles.dialogActions}>
              <Pressable onPress={() => setCreateOpen(false)} style={styles.secondaryAction}>
                <Text style={styles.secondaryActionText}>Cancel</Text>
              </Pressable>
              <Pressable disabled={!projectName.trim() || saving} onPress={() => void createProject()}
                style={[styles.primaryAction, (!projectName.trim() || saving) && styles.disabledAction]}>
                {saving ? <ActivityIndicator color="#08111D" /> : <Text style={styles.primaryActionText}>Create</Text>}
              </Pressable>
            </View>
          </View>
        </View>
      </Modal>

      <Modal visible={selectedProject !== null} transparent animationType="slide"
        onRequestClose={() => setSelectedProject(null)}>
        <View style={styles.modalBackdrop}>
          <View style={styles.projectSheet}>
            <View style={styles.sheetHeading}>
              <View style={styles.projectCopy}>
                <Text style={styles.dialogTitle}>{textValue(selectedProject?.name, 'Project')}</Text>
                <Text style={styles.pageSubtitle}>{projectFiles.length} project files</Text>
              </View>
              <Pressable onPress={() => setSelectedProject(null)}><Text style={styles.closeButton}>×</Text></Pressable>
            </View>
            {detailLoading ? <ActivityIndicator color={palette.accent} /> : null}
            {projectFiles.length === 0 ? <EmptyLine>No source files have been added yet.</EmptyLine> :
              <ScrollView style={styles.fileList}>
                {projectFiles.slice(0, 50).map((file, index) => (
                  <View key={textValue(file.id, String(index))} style={styles.fileRow}>
                    <Text style={styles.fileGlyph}>▤</Text>
                    <View style={styles.projectCopy}>
                      <Text style={styles.fileName}>{textValue(file.path, 'Project file')}</Text>
                      <Text style={styles.feedMeta}>{textValue(file.mimeType)}</Text>
                    </View>
                  </View>
                ))}
              </ScrollView>}
          </View>
        </View>
      </Modal>
    </View>
  );
}

const styles = StyleSheet.create({
  screen: {flex: 1, backgroundColor: palette.background},
  screenContent: {paddingHorizontal: 16, paddingTop: 18, paddingBottom: 30, flexGrow: 1},
  pageHeading: {flexDirection: 'row', alignItems: 'center', gap: 12, marginBottom: 18},
  pageHeadingCopy: {flex: 1},
  pageTitle: {color: palette.text, fontSize: 21, fontWeight: '800'},
  pageSubtitle: {color: palette.muted, fontSize: 12, marginTop: 4},
  schoolPanel: {backgroundColor: palette.surface, borderWidth: 1, borderColor: palette.border, borderRadius: 17, padding: 14, marginBottom: 15},
  schoolHeading: {flexDirection: 'row', alignItems: 'center', marginBottom: 18, gap: 11},
  schoolLogo: {width: 42, height: 42, borderRadius: 10},
  schoolLogoFallback: {width: 42, height: 42, alignItems: 'center', justifyContent: 'center'},
  schoolHeadingCopy: {flex: 1},
  schoolName: {color: palette.text, fontSize: 15, fontWeight: '700'},
  schoolRole: {color: palette.muted, fontSize: 10, marginTop: 3},
  verifiedMark: {color: palette.accent, fontSize: 19, fontWeight: '800'},
  sectionHeading: {flexDirection: 'row', alignItems: 'center', gap: 8, marginTop: 12, marginBottom: 8},
  sectionTitle: {color: palette.text, fontSize: 13, fontWeight: '700'},
  count: {color: palette.muted, fontSize: 10},
  feedCard: {backgroundColor: palette.raised, borderRadius: 10, padding: 11, marginBottom: 8},
  feedTitle: {color: palette.text, fontSize: 12, fontWeight: '700'},
  feedDetail: {color: '#C2C8D1', fontSize: 11, lineHeight: 16, marginTop: 4},
  feedMeta: {color: palette.muted, fontSize: 10, marginTop: 4},
  emptyLine: {color: palette.muted, fontSize: 11, paddingVertical: 7},
  emptyPanel: {flex: 1, minHeight: 250, alignItems: 'center', justifyContent: 'center', padding: 22, backgroundColor: palette.surface, borderRadius: 17, borderWidth: 1, borderColor: palette.border, marginTop: 8},
  emptyTitle: {color: palette.text, fontSize: 17, fontWeight: '700', marginTop: 14, textAlign: 'center'},
  emptyDescription: {color: palette.muted, fontSize: 12, lineHeight: 18, textAlign: 'center', marginTop: 8},
  errorText: {color: palette.danger, fontSize: 12, marginBottom: 12},
  codeMark: {width: 40, height: 40, borderRadius: 12, alignItems: 'center', justifyContent: 'center', backgroundColor: '#202B43'},
  codeMarkText: {color: palette.accent, fontSize: 17, fontWeight: '800'},
  addButton: {width: 38, height: 38, borderRadius: 12, backgroundColor: palette.raised, alignItems: 'center', justifyContent: 'center'},
  addButtonText: {color: palette.text, fontSize: 24, lineHeight: 26},
  loader: {marginTop: 42},
  codeEmptyGlyph: {color: palette.accent, fontSize: 42, fontWeight: '700'},
  primaryAction: {backgroundColor: palette.accent, borderRadius: 11, paddingHorizontal: 15, paddingVertical: 11, alignItems: 'center', justifyContent: 'center', marginTop: 15},
  primaryActionText: {color: '#08111D', fontSize: 12, fontWeight: '800'},
  projectCard: {flexDirection: 'row', alignItems: 'center', gap: 12, padding: 14, backgroundColor: palette.surface, borderWidth: 1, borderColor: palette.border, borderRadius: 14, marginBottom: 9},
  projectIcon: {width: 40, height: 40, borderRadius: 12, backgroundColor: '#202B43', alignItems: 'center', justifyContent: 'center'},
  projectIconText: {color: palette.accent, fontSize: 14, fontWeight: '800'},
  projectCopy: {flex: 1},
  projectName: {color: palette.text, fontSize: 13, fontWeight: '700'},
  projectMeta: {color: palette.muted, fontSize: 10, marginTop: 5},
  chevron: {color: palette.muted, fontSize: 24},
  modalBackdrop: {flex: 1, backgroundColor: 'rgba(0,0,0,0.66)', justifyContent: 'center', padding: 20},
  dialog: {backgroundColor: palette.surface, borderRadius: 17, borderWidth: 1, borderColor: palette.border, padding: 18},
  dialogTitle: {color: palette.text, fontSize: 17, fontWeight: '800'},
  projectInput: {color: palette.text, backgroundColor: palette.raised, borderRadius: 10, paddingHorizontal: 12, paddingVertical: 12, marginTop: 15},
  dialogActions: {flexDirection: 'row', justifyContent: 'flex-end', alignItems: 'center', gap: 10, marginTop: 8},
  secondaryAction: {paddingHorizontal: 12, paddingVertical: 11, marginTop: 15},
  secondaryActionText: {color: palette.muted, fontSize: 12, fontWeight: '600'},
  disabledAction: {opacity: 0.5},
  projectSheet: {maxHeight: '78%', backgroundColor: palette.surface, borderRadius: 18, padding: 18, borderWidth: 1, borderColor: palette.border},
  sheetHeading: {flexDirection: 'row', alignItems: 'center', marginBottom: 16},
  closeButton: {fontSize: 28, color: palette.muted, paddingHorizontal: 8},
  fileList: {maxHeight: 420},
  fileRow: {flexDirection: 'row', alignItems: 'center', paddingVertical: 10, borderBottomWidth: StyleSheet.hairlineWidth, borderBottomColor: palette.border, gap: 10},
  fileGlyph: {color: palette.accent, fontSize: 18},
  fileName: {color: palette.text, fontSize: 12, fontWeight: '600'},
});
