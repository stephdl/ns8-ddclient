<!--
  Copyright (C) 2022 Nethesis S.r.l.
  SPDX-License-Identifier: GPL-3.0-or-later
-->
<template>
  <cv-grid fullWidth>
    <cv-row>
      <cv-column class="page-title">
        <h2>{{ $t("hosts.title") }}</h2>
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
    <cv-row>
      <cv-column>
        <cv-tile light>
          <div v-if="hosts.length" class="toolbar mg-bottom">
            <NsButton
              kind="primary"
              :icon="Add20"
              :disabled="loading.getConfiguration"
              @click="showAddHost"
              >{{ $t("hosts.add_host") }}</NsButton
            >
            <NsButton
              kind="secondary"
              :icon="Restart20"
              :loading="loading.updateHosts"
              :disabled="loading.getConfiguration || loading.updateHosts"
              @click="updateHosts"
              >{{ $t("hosts.update_now") }}</NsButton
            >
          </div>
          <NsDataTable
            :allRows="tableRows"
            :columns="i18nTableColumns"
            :rawColumns="tableColumns"
            :sortable="true"
            :pageSizes="[10, 25, 50, 100]"
            :overflow-menu="true"
            :isLoading="loading.getConfiguration"
            :skeletonRows="3"
            :itemsPerPageLabel="core.$t('pagination.items_per_page')"
            :rangeOfTotalItemsLabel="core.$t('pagination.range_of_total_items')"
            :ofTotalPagesLabel="core.$t('pagination.of_total_pages')"
            :backwardText="core.$t('pagination.previous_page')"
            :forwardText="core.$t('pagination.next_page')"
            :pageNumberLabel="core.$t('pagination.page_number')"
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
  name: "Hosts",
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
    return this.$t("hosts.title") + " - " + this.appName;
  },
  data() {
    return {
      q: {
        page: "hosts",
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
      loading: {
        getConfiguration: false,
        updateHosts: false,
        removeHost: false,
      },
      error: {
        getConfiguration: "",
        updateHosts: "",
        removeHostModal: "",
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
      this.hosts = taskResult.output.hosts;
      this.loading.getConfiguration = false;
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

.toolbar {
  display: flex;
  gap: $spacing-03;
}

.break-word {
  word-wrap: break-word;
  max-width: 30vw;
}
</style>
