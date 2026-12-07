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
  PageTitleService,
} from "@nethserver/ns8-ui-lib";

export default {
  name: "Settings",
  mixins: [
    TaskService,
    IconService,
    UtilService,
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
      },
      error: {
        getConfiguration: "",
        configureModule: "",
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
</style>
