# frozen_string_literal: true

require_relative '../spec_helper'
require File.expand_path(File.dirname(__FILE__) + '/../support/controller_helper')

RSpec.configure do |c|
  c.include ControllerHelper
end

RSpec.describe 'Global Issue Template', type: :request do
  let(:user) { FactoryBot.create(:user, login: 'test-manager', password: 'password', language: 'en', admin: admin) }
  let(:project) { FactoryBot.create(:project, enabled_module_names: %w[issue_templates]) }

  before do
    FactoryBot.create(:member, roles: [Role.find_by(name: 'Issue templates viewer') || FactoryBot.create(:role, :issue_templates_viewer)], principal: user, project: project)

    login_request(user.login, 'password')
  end

  context '管理者の場合' do
    let(:admin) { true }

    it 'returns ok' do
      get orphaned_templates_global_issue_templates_path

      expect(response).to have_http_status :ok
    end
  end

  context '管理者ではない場合' do
    let(:admin) { false }

    it 'returns forbidden' do
      get orphaned_templates_global_issue_templates_path

      expect(response).to have_http_status :forbidden
    end
  end

  describe 'authorization' do
    let(:admin) { false }
    let(:tracker) { FactoryBot.create(:tracker, :with_default_status) }
    let!(:template) { FactoryBot.create(:global_issue_template, tracker: tracker, title: 'Original', enabled: false) }
    let(:valid_params) { { global_issue_template: { title: 'Changed', description: 'Changed', tracker_id: tracker.id } } }
    let(:invalid_params) { { global_issue_template: { title: '', description: '', tracker_id: tracker.id } } }

    shared_examples 'rejects every admin action' do
      it 'does not create a template' do
        expect { post global_issue_templates_path, params: valid_params }.not_to change(GlobalIssueTemplate, :count)
        expect_rejected
      end

      it 'does not update a template' do
        put global_issue_template_path(template), params: valid_params
        expect_rejected
        expect(template.reload.title).to eq 'Original'
      end

      it 'does not destroy a template' do
        expect { delete global_issue_template_path(template) }.not_to change(GlobalIssueTemplate, :count)
        expect_rejected
      end

      it 'does not render the form with invalid params' do
        post global_issue_templates_path, params: invalid_params
        expect_rejected

        put global_issue_template_path(template), params: invalid_params
        expect_rejected
      end

      it 'does not reveal whether a template exists' do
        [template.id, 0].each do |id|
          get global_issue_template_path(id)
          expect_rejected

          put global_issue_template_path(id), params: valid_params
          expect_rejected

          delete global_issue_template_path(id)
          expect_rejected
        end
      end
    end

    context 'when logged in as a non-admin user' do
      def expect_rejected
        expect(response).to have_http_status :forbidden
      end

      include_examples 'rejects every admin action'

      it 'allows preview' do
        post preview_global_issue_templates_path, params: { global_issue_template: { description: 'Preview text' } }
        expect(response).to have_http_status :ok
      end
    end

    context 'when not logged in' do
      before { reset! }

      def expect_rejected
        expect(response).to have_http_status :found
        expect(response.location).to include signin_path
      end

      include_examples 'rejects every admin action'
    end

    context 'when logged in as an admin' do
      let(:admin) { true }

      it 'updates and destroys a template' do
        put global_issue_template_path(template), params: valid_params
        expect(template.reload.title).to eq 'Changed'

        expect { delete global_issue_template_path(template) }.to change(GlobalIssueTemplate, :count).by(-1)
      end
    end
  end
end
