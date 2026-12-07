<!--
  Copyright (C) 2022 Nethesis S.r.l.
  SPDX-License-Identifier: GPL-3.0-or-later
-->
<template>
  <cv-grid fullWidth>
    <cv-row>
      <cv-column class="page-title">
        <h2>{{ $t("settings.title") }}</h2>
        <div class="title-description mg-bottom-md">
          <i18n path="settings.ddclient_documentation" tag="p">
            <template v-slot:documentation>
              <cv-link
                href="https://ddclient.net/"
                target="_blank"
                rel="noreferrer"
              >
                ddclient.net
              </cv-link>
            </template>
          </i18n>
        </div>
      </cv-column>
    </cv-row>
    <cv-row v-if="error.getConfiguration">
      <cv-column>
        <NsInlineNotification
          kind="error"
          :title="$t('action.get-configuration')"
          :description="error.getConfiguration"
          :showCloseButton="false"
        />
      </cv-column>
    </cv-row>
    <cv-row v-if="error.updateHosts">
      <cv-column>
        <NsInlineNotification
          kind="error"
          :title="$t('action.update-hosts')"
          :description="error.updateHosts"
          :showCloseButton="false"
        />
      </cv-column>
    </cv-row>
    <cv-row v-if="error.removeHost">
      <cv-column>
        <NsInlineNotification
          kind="error"
          :title="$t('action.remove-host')"
          :description="error.removeHost"
          :showCloseButton="false"
        />
      </cv-column>
    </cv-row>
    <cv-row>
      <cv-column class="page-subtitle">
        <h4>{{ $t("hosts.title") }}</h4>
      </cv-column>
    </cv-row>
    <cv-row>
      <cv-column>
        <cv-tile light>
          <div v-if="hosts.length" class="toolbar mg-bottom">
            <NsButton
              kind="secondary"
              :icon="Restart20"
              :loading="loading.updateHosts"
              :disabled="loading.getConfiguration || loading.updateHosts"
              @click="updateHosts"
              >{{ $t("hosts.update_now") }}</NsButton
            >
            <NsButton
              kind="primary"
              :icon="Add20"
              :disabled="loading.getConfiguration"
              @click="showAddHost"
              >{{ $t("hosts.add_host") }}</NsButton
            >
          </div>
          <NsDataTable
            :allRows="tableRows"
            :columns="i18nTableColumns"
            :rawColumns="tableColumns"
            :sortable="true"
            :pageSizes="[]"
            :overflow-menu="true"
            :isLoading="loading.getConfiguration"
            :skeletonRows="3"
            @updatePage="tablePage = $event"
          >
            <template slot="empty-state">
              <NsEmptyState :title="$t('hosts.no_hosts')">
                <template #description>
                  <div class="mg-bottom">
                    {{ $t("hosts.no_hosts_description") }}
                  </div>
                  <NsButton kind="primary" :icon="Add20" @click="showAddHost">{{
                    $t("hosts.add_host")
                  }}</NsButton>
                </template>
              </NsEmptyState>
            </template>
            <template slot="data">
              <cv-data-table-row
                v-for="(row, rowIndex) in tablePage"
                :key="`${rowIndex}`"
                :value="`${rowIndex}`"
              >
                <cv-data-table-cell class="break-word">{{
                  row.host
                }}</cv-data-table-cell>
                <cv-data-table-cell>{{ row.protocol }}</cv-data-table-cell>
                <cv-data-table-cell>{{
                  row.ipv6 ? $t("hosts.yes") : $t("hosts.no")
                }}</cv-data-table-cell>
                <cv-data-table-cell>{{
                  row.published_ip || "-"
                }}</cv-data-table-cell>
                <cv-data-table-cell>{{
                  lastUpdate(row.mtime)
                }}</cv-data-table-cell>
                <cv-data-table-cell>
                  <cv-interactive-tooltip
                    v-if="row.entry_error"
                    direction="bottom"
                  >
                    <template slot="trigger">
                      <NsTag
                        kind="warm-gray"
                        :label="$t('hosts.not_updated')"
                      />
                    </template>
                    <template slot="content">{{
                      entryErrorMessage(row)
                    }}</template>
                  </cv-interactive-tooltip>
                  <NsTag
                    v-else
                    :kind="statusKind(row.state)"
                    :label="statusLabel(row.state)"
                  />
                </cv-data-table-cell>
                <cv-data-table-cell class="table-overflow-menu-cell">
                  <cv-overflow-menu flip-menu class="table-overflow-menu">
                    <cv-overflow-menu-item @click="showEditHost(row)">
                      <NsMenuItem
                        :icon="Edit20"
                        :label="$t('hosts.edit_host')"
                      />
                    </cv-overflow-menu-item>
                    <NsMenuDivider />
                    <cv-overflow-menu-item danger @click="showDeleteHost(row)">
                      <NsMenuItem
                        :icon="TrashCan20"
                        :label="$t('hosts.delete_host')"
                      />
                    </cv-overflow-menu-item>
                  </cv-overflow-menu>
                </cv-data-table-cell>
              </cv-data-table-row>
            </template>
          </NsDataTable>
        </cv-tile>
      </cv-column>
    </cv-row>
    <cv-row>
      <cv-column class="page-subtitle">
        <h4>{{ $t("settings.global_settings") }}</h4>
      </cv-column>
    </cv-row>
    <cv-row>
      <cv-column>
        <cv-tile light>
          <cv-form @submit.prevent="configureModule">
            <!-- advanced options -->
            <cv-accordion ref="accordion" class="maxwidth mg-bottom">
              <cv-accordion-item :open="toggleAccordion[0]">
                <template slot="title">{{ $t("settings.advanced") }}</template>
                <template slot="content">
                  <cv-dropdown
                    :light="true"
                    :value="ddclient_daemon"
                    v-model="ddclient_daemon"
                    :up="false"
                    :inline="false"
                    :helper-text="$t('settings.ddclient_daemon_helper_text')"
                    :hide-selected="false"
                    :invalid-message="$t(error.ddclient_daemon)"
                    :label="$t('settings.select_ddclient_daemon_renew')"
                    class="mg-bottom"
                    :disabled="
                      loading.getConfiguration || loading.configureModule
                    "
                  >
                    <cv-dropdown-item selected value="300">{{
                      $t("settings.ddclient_daemon_300s")
                    }}</cv-dropdown-item>
                    <cv-dropdown-item value="600">{{
                      $t("settings.ddclient_daemon_600s")
                    }}</cv-dropdown-item>
                    <cv-dropdown-item value="900">{{
                      $t("settings.ddclient_daemon_900s")
                    }}</cv-dropdown-item>
                    <cv-dropdown-item value="1200">{{
                      $t("settings.ddclient_daemon_1200s")
                    }}</cv-dropdown-item>
                    <cv-dropdown-item value="1500">{{
                      $t("settings.ddclient_daemon_1500s")
                    }}</cv-dropdown-item>
                    <cv-dropdown-item value="1800">{{
                      $t("settings.ddclient_daemon_1800s")
                    }}</cv-dropdown-item>
                    <cv-dropdown-item value="3600">{{
                      $t("settings.ddclient_daemon_3600s")
                    }}</cv-dropdown-item>
                  </cv-dropdown>
                  <cv-radio-group :vertical="true" class="mg-bottom">
                    <cv-radio-button
                      v-model="ddclient_ip_source"
                      name="ip_source"
                      value="web"
                      :label="$t('settings.ip_source_web')"
                      :disabled="
                        loading.getConfiguration || loading.configureModule
                      "
                    />
                    <cv-radio-button
                      v-model="ddclient_ip_source"
                      name="ip_source"
                      value="static"
                      :label="$t('settings.ip_source_static')"
                      :disabled="
                        loading.getConfiguration || loading.configureModule
                      "
                    />
                  </cv-radio-group>
                  <template v-if="ddclient_ip_source === 'web'">
                    <NsTextInput
                      :label="$t('settings.ddclient_webv4')"
                      placeholder="api.ipify.org"
                      v-model.trim="ddclient_webv4"
                      class="mg-bottom"
                      :invalid-message="$t(error.ddclient_webv4)"
                      :disabled="
                        loading.getConfiguration || loading.configureModule
                      "
                      ref="ddclient_webv4"
                    />
                    <NsTextInput
                      :label="$t('settings.ddclient_webv6')"
                      placeholder="api6.ipify.org"
                      v-model.trim="ddclient_webv6"
                      class="mg-bottom"
                      :invalid-message="$t(error.ddclient_webv6)"
                      :disabled="
                        loading.getConfiguration || loading.configureModule
                      "
                      ref="ddclient_webv6"
                    />
                  </template>
                  <template v-else>
                    <NsTextInput
                      :label="$t('settings.ddclient_staticv4')"
                      placeholder="203.0.113.10"
                      v-model.trim="ddclient_staticv4"
                      class="mg-bottom"
                      :invalid-message="$t(error.ddclient_staticv4)"
                      :disabled="
                        loading.getConfiguration || loading.configureModule
                      "
                      ref="ddclient_staticv4"
                    />
                    <NsTextInput
                      :label="$t('settings.ddclient_staticv6')"
                      placeholder="2001:db8::10"
                      v-model.trim="ddclient_staticv6"
                      class="mg-bottom"
                      :invalid-message="$t(error.ddclient_staticv6)"
                      :disabled="
                        loading.getConfiguration || loading.configureModule
                      "
                      ref="ddclient_staticv6"
                    />
                  </template>
                </template>
              </cv-accordion-item>
            </cv-accordion>
            <cv-row v-if="error.configureModule">
              <cv-column>
                <NsInlineNotification
                  kind="error"
                  :title="$t('action.configure-module')"
                  :description="error.configureModule"
                  :showCloseButton="false"
                />
              </cv-column>
            </cv-row>
            <NsButton
              kind="primary"
              :icon="Save20"
              :loading="loading.configureModule"
              :disabled="loading.getConfiguration || loading.configureModule"
              >{{ $t("settings.save") }}</NsButton
            >
          </cv-form>
        </cv-tile>
      </cv-column>
    </cv-row>
    <HostModal
      :isShown="isHostModalShown"
      :host="currentHost"
      @hide="isHostModalShown = false"
      @saved="onHostSaved"
    />
    <NsDangerDeleteModal
      :isShown="isDeleteModalShown"
      :name="currentHost ? currentHost.host : ''"
      :title="$t('hosts.delete_host')"
      :warning="core.$t('common.please_read_carefully')"
      :description="$t('hosts.delete_description')"
      :typeToConfirm="
        $t('hosts.type_host_to_confirm', {
          name: currentHost ? currentHost.host : '',
        })
      "
      :cancelLabel="core.$t('common.cancel')"
      :deleteLabel="core.$t('common.understood_delete')"
      :isErrorShown="!!error.removeHostModal"
      :errorTitle="$t('action.remove-host')"
      :errorDescription="error.removeHostModal"
      :loading="loading.removeHost"
      @hide="isDeleteModalShown = false"
      @confirmDelete="removeHost"
    />
  </cv-grid>
</template>

<script>
import to from "await-to-js";
import { mapState } from "vuex";
import {
  QueryParamService,
  UtilService,
  TaskService,
  IconService,
  DateTimeService,
  PageTitleService,
} from "@nethserver/ns8-ui-lib";
import HostModal from "@/components/HostModal.vue";

export default {
  name: "Settings",
  components: { HostModal },
  mixins: [
    TaskService,
    IconService,
    UtilService,
    DateTimeService,
    QueryParamService,
    PageTitleService,
  ],
  pageTitle() {
    return this.$t("settings.title") + " - " + this.appName;
  },
  data() {
    return {
      q: {
        page: "settings",
      },
      urlCheckInterval: null,
      hosts: [],
      tablePage: [],
      tableColumns: [
        "host",
        "protocol",
        "ipv6",
        "published_ip",
        "mtime",
        "state",
      ],
      currentHost: null,
      isHostModalShown: false,
      isDeleteModalShown: false,
      ddclient_daemon: "300",
      ddclient_ip_source: "web",
      ddclient_webv4: "",
      ddclient_webv6: "",
      ddclient_staticv4: "",
      ddclient_staticv6: "",
      toggleAccordion: [false],
      loading: {
        getConfiguration: false,
        configureModule: false,
        updateHosts: false,
        removeHost: false,
      },
      error: {
        getConfiguration: "",
        configureModule: "",
        updateHosts: "",
        removeHost: "",
        removeHostModal: "",
        ddclient_daemon: "",
        ddclient_webv4: "",
        ddclient_webv6: "",
        ddclient_staticv4: "",
        ddclient_staticv6: "",
      },
    };
  },
  computed: {
    ...mapState(["instanceName", "core", "appName"]),
    i18nTableColumns() {
      return this.tableColumns.map((column) => this.$t("hosts.col_" + column));
    },
    tableRows() {
      return this.hosts.map((h) => {
        const st = h.status;
        const ips = st ? [st.ipv4, st.ipv6].filter((ip) => ip) : [];
        return {
          ...h,
          published_ip: ips.join(", "),
          mtime: st ? st.mtime : 0,
          state: st ? st.state || "unknown" : "",
        };
      });
    },
  },
  created() {
    this.getConfiguration();
  },
  beforeRouteEnter(to, from, next) {
    next((vm) => {
      vm.watchQueryData(vm);
      vm.urlCheckInterval = vm.initUrlBindingForApp(vm, vm.q.page);
    });
  },
  beforeRouteLeave(to, from, next) {
    clearInterval(this.urlCheckInterval);
    next();
  },
  methods: {
    lastUpdate(mtime) {
      return mtime
        ? this.formatDateDistance(mtime * 1000, new Date(), {
            addSuffix: true,
          })
        : this.$t("hosts.never");
    },
    statusKind(state) {
      if (state === "good" || state === "nochg") {
        return "green";
      }
      return state === "" || state === "unknown" ? "gray" : "red";
    },
    statusLabel(state) {
      if (state === "") {
        return this.$t("hosts.status_not_checked");
      }
      return this.$te("hosts.status_" + state)
        ? this.$t("hosts.status_" + state)
        : state;
    },
    entryErrorMessage(host) {
      const e = host.entry_error;
      return e.error === "unsupported_protocol"
        ? this.$t("settings.unsupported_protocol_description", {
            protocol: host.protocol,
          })
        : this.$t("settings.entry_" + e.error + "_description", {
            field: e.field,
          });
    },
    showAddHost() {
      this.currentHost = null;
      this.isHostModalShown = true;
    },
    showEditHost(row) {
      this.currentHost = this.hosts.find((h) => h.id === row.id);
      this.isHostModalShown = true;
    },
    showDeleteHost(row) {
      this.currentHost = this.hosts.find((h) => h.id === row.id);
      this.error.removeHostModal = "";
      this.isDeleteModalShown = true;
    },
    onHostSaved() {
      this.isHostModalShown = false;
      this.getConfiguration();
    },
    async getConfiguration() {
      this.loading.getConfiguration = true;
      this.error.getConfiguration = "";
      const taskAction = "get-configuration";
      const eventId = this.getUuid();

      // register to task error
      this.core.$root.$once(
        `${taskAction}-aborted-${eventId}`,
        this.getConfigurationAborted
      );

      // register to task completion
      this.core.$root.$once(
        `${taskAction}-completed-${eventId}`,
        this.getConfigurationCompleted
      );

      const res = await to(
        this.createModuleTaskForApp(this.instanceName, {
          action: taskAction,
          extra: {
            title: this.$t("action." + taskAction),
            isNotificationHidden: true,
            eventId,
          },
        })
      );
      const err = res[0];

      if (err) {
        console.error(`error creating task ${taskAction}`, err);
        this.error.getConfiguration = this.getErrorMessage(err);
        this.loading.getConfiguration = false;
        return;
      }
    },
    getConfigurationAborted(taskResult, taskContext) {
      console.error(`${taskContext.action} aborted`, taskResult);
      this.error.getConfiguration = this.$t("error.generic_error");
      this.loading.getConfiguration = false;
    },
    getConfigurationCompleted(taskContext, taskResult) {
      const config = taskResult.output;
      this.hosts = config.hosts;
      this.ddclient_daemon = config.ddclient_daemon;
      this.ddclient_ip_source = config.ddclient_ip_source;
      this.ddclient_webv4 = config.ddclient_webv4;
      this.ddclient_webv6 = config.ddclient_webv6;
      this.ddclient_staticv4 = config.ddclient_staticv4;
      this.ddclient_staticv6 = config.ddclient_staticv6;
      // The static addresses live in the accordion: keep them in sight
      this.toggleAccordion = [config.ddclient_ip_source === "static"];

      this.loading.getConfiguration = false;
    },
    validateConfigureModule() {
      this.clearErrors(this);

      if (this.ddclient_ip_source === "static" && !this.ddclient_staticv4) {
        this.error.ddclient_staticv4 = "common.required";
        this.focusElement("ddclient_staticv4");
        return false;
      }
      return true;
    },
    configureModuleValidationFailed(validationErrors) {
      this.loading.configureModule = false;
      let focusAlreadySet = false;

      for (const validationError of validationErrors) {
        const param = validationError.parameter;
        const key = "settings." + validationError.error;
        this.error[param] = this.$te(key) ? key : "common.required";

        if (!focusAlreadySet && this.$refs[param]) {
          this.toggleAccordion = [true];
          this.focusElement(param);
          focusAlreadySet = true;
        }
      }
    },
    async configureModule() {
      const isValidationOk = this.validateConfigureModule();
      if (!isValidationOk) {
        return;
      }

      this.loading.configureModule = true;
      const taskAction = "configure-module";
      const eventId = this.getUuid();

      // register to task error
      this.core.$root.$once(
        `${taskAction}-aborted-${eventId}`,
        this.configureModuleAborted
      );

      // register to task validation
      this.core.$root.$once(
        `${taskAction}-validation-failed-${eventId}`,
        this.configureModuleValidationFailed
      );

      // register to task completion
      this.core.$root.$once(
        `${taskAction}-completed-${eventId}`,
        this.configureModuleCompleted
      );
      const res = await to(
        this.createModuleTaskForApp(this.instanceName, {
          action: taskAction,
          data: {
            ddclient_daemon: this.ddclient_daemon,
            ddclient_ip_source: this.ddclient_ip_source,
            ddclient_webv4: this.ddclient_webv4,
            ddclient_webv6: this.ddclient_webv6,
            ddclient_staticv4: this.ddclient_staticv4,
            ddclient_staticv6: this.ddclient_staticv6,
          },
          extra: {
            title: this.$t("settings.instance_configuration", {
              instance: this.instanceName,
            }),
            description: this.$t("settings.configuring"),
            eventId,
          },
        })
      );
      const err = res[0];

      if (err) {
        console.error(`error creating task ${taskAction}`, err);
        this.error.configureModule = this.getErrorMessage(err);
        this.loading.configureModule = false;
        return;
      }
    },
    configureModuleAborted(taskResult, taskContext) {
      console.error(`${taskContext.action} aborted`, taskResult);
      this.error.configureModule = this.$t("error.generic_error");
      this.loading.configureModule = false;
    },
    configureModuleCompleted() {
      this.loading.configureModule = false;

      // reload configuration
      this.getConfiguration();
    },
    async updateHosts() {
      this.loading.updateHosts = true;
      this.error.updateHosts = "";
      const taskAction = "update-hosts";
      const eventId = this.getUuid();

      this.core.$root.$once(
        `${taskAction}-aborted-${eventId}`,
        this.updateHostsAborted
      );
      this.core.$root.$once(
        `${taskAction}-completed-${eventId}`,
        this.updateHostsCompleted
      );
      const res = await to(
        this.createModuleTaskForApp(this.instanceName, {
          action: taskAction,
          data: {},
          extra: {
            title: this.$t("action." + taskAction),
            isProgressNotified: false,
            eventId,
          },
        })
      );
      const err = res[0];

      if (err) {
        console.error(`error creating task ${taskAction}`, err);
        this.error.updateHosts = this.getErrorMessage(err);
        this.loading.updateHosts = false;
      }
    },
    updateHostsAborted(taskResult, taskContext) {
      console.error(`${taskContext.action} aborted`, taskResult);
      this.error.updateHosts = this.$t("error.generic_error");
      this.loading.updateHosts = false;
    },
    updateHostsCompleted() {
      this.loading.updateHosts = false;
      this.getConfiguration();
    },
    async removeHost() {
      this.loading.removeHost = true;
      this.error.removeHostModal = "";
      const taskAction = "remove-host";
      const eventId = this.getUuid();

      this.core.$root.$once(
        `${taskAction}-aborted-${eventId}`,
        this.removeHostAborted
      );
      this.core.$root.$once(
        `${taskAction}-completed-${eventId}`,
        this.removeHostCompleted
      );
      const res = await to(
        this.createModuleTaskForApp(this.instanceName, {
          action: taskAction,
          data: { id: this.currentHost.id },
          extra: {
            title: this.$t("action." + taskAction),
            description: this.$t("settings.configuring"),
            eventId,
          },
        })
      );
      const err = res[0];

      if (err) {
        console.error(`error creating task ${taskAction}`, err);
        this.error.removeHostModal = this.getErrorMessage(err);
        this.loading.removeHost = false;
      }
    },
    removeHostAborted(taskResult, taskContext) {
      console.error(`${taskContext.action} aborted`, taskResult);
      this.error.removeHostModal = this.$t("error.generic_error");
      this.loading.removeHost = false;
    },
    removeHostCompleted() {
      this.loading.removeHost = false;
      this.isDeleteModalShown = false;
      this.getConfiguration();
    },
  },
};
</script>

<style scoped lang="scss">
@import "../styles/carbon-utils";
.mg-bottom {
  margin-bottom: $spacing-06;
}

.maxwidth {
  max-width: 38rem;
}

.toolbar {
  display: flex;
  justify-content: flex-end;
  gap: $spacing-03;
}

.break-word {
  word-wrap: break-word;
  max-width: 30vw;
}
</style>
